local function module(ctx,name)
    return import("tools.pipeline.domains." .. name,{rootdir=ctx.root,anonymous=true})
end

local function read(ctx,file)
    return import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true}).read(file)
end

function verdict(ctx,out,err)
    local lines = module(ctx,"backlog.common").lines(out)
    assert(err == "" and #lines == 3,"unexpected worker diagnostics or line count")
    assert(module(ctx,"backlog.abi").check_guest(lines),"worker ABI v2 verdict missing")
    local catalog = read(ctx,path.join(ctx.root,"tools/pipeline/domains/build/catalog.json"))
    assert(#catalog.wire == 51 and lines[1] == "CASES " .. table.concat(catalog.wire," "),"wrong worker identity")
    return true
end

local function selection(ctx,inventory,catalog)
    local discovery = module(ctx,"verification.discovery.inventory")
    local errors = discovery.packages(ctx.root,inventory)
    table.join2(errors,discovery.movement(inventory.Packages,{}))
    assert(#errors == 0,table.concat(errors,"\n"))
    local packages,found,selected = {},{},{}
    local valid,wire = false,{}
    for _,suite in ipairs(inventory.Suites) do
        if discovery.worker_suite(suite) then valid = true end
        if suite.Id == "worker-abi" then
            for _,id in ipairs(suite.Cases) do if id:match("^[VR]%d+$") then table.insert(wire,id) end end
        end
    end
    assert(valid and #wire == 51 and table.concat(wire," ") == table.concat(catalog.wire," "),"invalid movement ABI suite")
    for _,row in ipairs(inventory.Packages) do
        if row.State == "current" then
            assert(not packages[row.Language],"duplicate active language")
            packages[row.Language] = row
        end
    end
    assert(#catalog.Targets == 9 and #inventory.Languages == 9,"expected nine language targets")
    if ctx.subject then
        assert((ctx.command == "check-addon" or ctx.command == "package") and not ctx.inputs.language,"unexpected addon subject")
        local id = ctx.subject:match("^movement%-([a-z0-9]+)$")
        if not (id and packages[id] and packages[id].Id == ctx.subject) then
            print("unknown movement package")
            raise("unknown addon %s",ctx.subject)
        end
        found[id] = true
    elseif ctx.inputs.language then
        for value in (ctx.inputs.language..","):gmatch("(.-),") do
            local key = value:trim():lower()
            local match
            for _,target in ipairs(catalog.Targets) do
                if key == target.Id or key == target.Name:lower() or key == target.Alias then match = target.Id end
            end
            assert(match,"unknown language " .. key)
            found[match] = true
        end
    else
        assert(ctx.command ~= "check-addon","missing addon ID")
        for _,id in ipairs(inventory.Languages) do found[id] = true end
    end
    local seen = {}
    for _,target in ipairs(catalog.Targets) do
        local item = assert(packages[target.Id],"missing package "..target.Id)
        assert(not seen[target.Id] and item.Path == "addons/"..target.Id.."/movement" and
            item.Id == "movement-"..target.Id and table.concat(item.Sources,"\n") == table.concat(target.Sources,"\n"),
            "unexpected target source inventory "..target.Id)
        if item.Assemblies then assert(table.concat(item.Assemblies,"\n") == table.concat(catalog.Assemblies,"\n"),"managed order differs") end
        seen[target.Id]=true
        if found[target.Id] then table.insert(selected,{target=target,item=item}); found[target.Id]=nil end
    end
    assert(table.empty(found) and #selected > 0,"incomplete addon selection")
    return selected
end

function worker_capture(entry,files,log,diagnostics,invoke,fields)
    fields = fields or {log="testLogSha256",diagnostics="workerStderrSha256"}
    local out,err,failure
    try {
        function () out,err = invoke() end,
        catch {function (reason) failure = tostring(reason) end}
    }
    local evidence_errors = {}
    local function capture(file,field)
        try {
            function () entry[field] = files.file_hash(file) end,
            catch {function (reason) evidence_errors[field] = tostring(reason) end}
        }
    end
    capture(log,fields.log)
    capture(diagnostics,fields.diagnostics)
    if not table.empty(evidence_errors) then entry.evidence_errors = evidence_errors end
    if failure then raise("%s",failure) end
    assert(table.empty(evidence_errors),"worker stream evidence unavailable")
    assert(type(out) == "string" and type(err) == "string" and entry[fields.log] == files.digest(out) and
           entry[fields.diagnostics] == files.digest(err),"worker stream evidence differs")
    return out,err
end

local function fixture(ctx,e,entry,work,logs,worker,module_path,payload)
    local profile = entry.profile
    local args = {"--check-addon",profile}
    if profile ~= "direct" then table.insert(args,module_path) end
    table.insert(args,payload)
    local function stable()
        assert(entry.workerSha256 == e.files.file_hash(worker.file) and entry.moduleSha256 == e.files.file_hash(module_path)
           and entry.artifactSha256 == e.files.file_hash(payload),"changed worker or guest during verification")
    end
    entry.stage = "worker"
    entry.workerSha256 = worker.sha256
    entry.counts = {fixtures=1,started=0,passed=0}
    stable()
    local log = path.join(logs,"test.log")
    local diagnostics = path.join(logs,"worker.stderr")
    local out,err = worker_capture(entry,e.files,log,diagnostics,function ()
        return e.invoke(e,worker.file,args,{timeout=600000,curdir=work,stdout=log,stderr=diagnostics,
            started=function () entry.counts.started=1 end,exited=function (code) entry.exitCode=code end})
    end)
    stable()
    assert(entry.counts.started == 1 and entry.exitCode == 0 and entry.testLogSha256 == e.files.file_hash(log) and
           entry.workerStderrSha256 == e.files.file_hash(diagnostics),"worker did not finish or stream evidence changed")
    verdict(ctx,out,err)
    entry.counts.passed = 1
    entry.wireCounts = {accepted=16,refused=35,recovered=35}
end

function publish_export(files,work,products,stamp,metadata,verify)
    local staged_stamp = path.join(files.unique(work),"portable.json")
    files.write_record(staged_stamp,metadata)
    table.insert(products,{source=staged_stamp,destination=stamp,sha256=files.file_hash(staged_stamp)})
    files.publish_set(products,work,verify)
end

local function child(ctx,e,claim,inventory,row,worker,blocked)
    local proof = module(ctx,"build.proof")
    local tools = module(ctx,"backlog.common")
    local guest = module(ctx,"build.guest_tools")
    local keys = module(ctx,"build.freshness")
    local target,item = row.target,row.item
    local id,profile = item.Language,target.Profile
    local file = target.File or "addon.wasm"
    return proof.execute(ctx,e,claim,item.Path,function(entry,work,logs)
        entry.addon,entry.language,entry.version,entry.profile = item.Id,id,item.Version,profile
        entry.abi,entry.suite,entry.realm,entry.realmProfiles = 2,item.Suite,"shared",{"client","server"}
        entry.build.role,entry.build.target = "guest","wasm32"
        entry.counts,entry.skipped = {fixtures=0,passed=0},{{what="client and server execution",reason="not a live host run"}}
        if blocked then
            entry.result = "blocked"
            entry.blockedBy = path.relative(blocked,path.join(claim.data,"validation",item.Path,claim.run))
            table.insert(entry.skipped,{what="package and shared worker fixture",reason="worker build failed"})
            return
        end
        if not worker then table.insert(entry.skipped,{what="shared worker fixture",reason="build only"}) end
        local task = table.copy(ctx)
        task.work_dir,task.name,task.scope = work,"build-addons","case"
        task.backlog_env,task.backlog_tools = e,{}
        if ctx.slot then tools = module(ctx,"build.slot_sdk").bind(task,e) end
        entry.inputPaths = keys.guest_inputs(ctx,item)
        entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
        entry.recordSha256 = entry.inputs["tools/pipeline/domains/build/catalog.json"]
        entry.inputRecordSha256 = module(ctx,"verification.discovery.evidence").record(inventory,item.Id)
        entry.stage = "tools"
        local markers = guest.records(task,tools,id)
        entry.toolRecords = markers
        local payload = path.join(e.data,"exports",item.Path,file)
        local reactor = profile ~= "direct" and path.join(e.data,"exports/addons/runtimes",profile..".wasm") or payload
        local stamp = path.join(e.data,"build",item.Path,"portable.json")
        local runtime = profile ~= "direct" and keys.runtime(ctx,ctx.root,profile,markers) or "direct"
        local key = e.files.digest(e.files.fingerprint(entry.inputs) .. e.files.fingerprint(markers) .. runtime .. entry.inputRecordSha256)
        local function produce()
            entry.stage = "compile"
            if id == "csharp" then guest.managed_selection(task) end
            if not ctx.inputs.rebuild and os.isfile(stamp) and os.isfile(payload) and os.isfile(reactor) then
                local old = read(ctx,stamp)
                if old.inputs == key and old.payload == e.files.file_hash(payload) and old.module == e.files.file_hash(reactor) then
                    local copy = path.join(work,file)
                    e.files.publish(payload,copy,old.payload)
                    local vm = copy
                    if reactor ~= payload then
                        vm = path.join(work,profile..".wasm")
                        e.files.publish(reactor,vm,old.module)
                    end
                    entry.reused = true
                    return vm,copy
                end
            end
            return module(ctx,"backlog.guest_compile").compile(task,tools,target,work)
        end
        local vm,staged = guest.build(proof,entry,function() return guest.versions(task,tools,id,entry) end,produce)
        entry.moduleSha256,entry.artifactSha256 = e.files.file_hash(vm),e.files.file_hash(staged)
        entry.build.artifacts = {module=entry.moduleSha256,payload=entry.artifactSha256}
        if worker then fixture(task,e,entry,work,logs,worker,vm,staged) end
        entry.stage = "export"
        task.backlog_tools = {}
        assert(e.files.fingerprint(markers) == e.files.fingerprint(guest.records(task,tools,id)),"guest SDK drift")
        assert(keys.state(ctx,ctx.root,entry,read(ctx,path.join(ctx.root,"tools/tests/expected.json"))) == "current","guest inputs changed before export")
        local function verify_publication()
            assert(e.files.file_hash(payload) == entry.artifactSha256 and e.files.file_hash(reactor) == entry.moduleSha256,"published guest changed")
        end
        if entry.reused then
            verify_publication()
        else
            local products = {{source=staged,destination=payload,sha256=entry.artifactSha256}}
            if reactor ~= payload then table.insert(products,{source=vm,destination=reactor,sha256=entry.moduleSha256}) end
            publish_export(e.files,work,products,stamp,
                {inputs=key,runtime=runtime,module=entry.moduleSha256,payload=entry.artifactSha256},verify_publication)
        end
    end)
end

function run(ctx,e)
    local inventory = read(ctx,path.join(ctx.root,"tools/tests/expected.json"))
    local catalog = read(ctx,path.join(ctx.root,"tools/pipeline/domains/build/catalog.json"))
    local selected = selection(ctx,inventory,catalog)
    local verify = ctx.command == "check" or ctx.command == "check-addon"
    local proof = module(ctx,"build.proof")
    local worker_subject = "game/runtime/addon-worker/build"
    local subjects = {"workspace/addons"}
    if verify then table.insert(subjects,worker_subject) end
    for _,row in ipairs(selected) do table.insert(subjects,row.item.Path) end
    local claim = proof.claim(ctx,e,subjects)
    local result = proof.execute(ctx,e,claim,subjects[1],function(matrix)
        matrix.build.role,matrix.children = "addon matrix",{}
        matrix.counts = {expected=#selected,selected=#selected,passed=0,failed=0,executed=0,blocked=0}
        e.files.exclusive(path.join(e.data,"locks/native-products.lock"),function()
            local worker,blocked
            if verify then
                local receipt = proof.execute(ctx,e,claim,worker_subject,function(entry,work,logs)
                    entry.inputPaths = {"Cargo.lock","Cargo.toml",".cargo","game/runtime/addon-worker","game/runtime/bindings",
                        "engine/wasmtime","tools/pipeline/core","tools/pipeline/domains/build"}
                    entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
                    module(ctx,"build.workspace").versions(ctx,e,entry)
                    entry.stage = "build-worker"
                    local log,diagnostics = path.join(logs,"build.log"),path.join(logs,"build.stderr")
                    worker_capture(entry,e.files,log,diagnostics,function()
                        return module(ctx,"build.cargo").invoke(ctx,e,{"build","-p","wreckshop-worker","--locked","--offline"},
                            {stdout=log,stderr=diagnostics,exited=function(code) entry.exitCode=code end})
                    end,{log="buildLogSha256",diagnostics="buildStderrSha256"})
                    worker = {file=path.join(e.output,"debug","wreckshop-worker"..e.exe_suffix)}
                    entry.build.artifacts = {["wreckshop-worker"]=e.files.file_hash(worker.file)}
                end)
                local worker_receipt = path.join(claim.data,"validation",worker_subject,claim.run,"result.json")
                matrix.worker = path.relative(worker_receipt,path.join(claim.data,"validation",subjects[1],claim.run))
                if receipt.result ~= "pass" then blocked = worker_receipt
                else worker.sha256 = assert(receipt.build.artifacts["wreckshop-worker"],"missing worker digest") end
            end
            for _,row in ipairs(selected) do
                assert(not ctx.cancelled(),"cancelled during guest matrix")
                local status = child(ctx,e,claim,inventory,row,worker,blocked)
                local totals = matrix.counts
                if status.result == "blocked" then totals.blocked=totals.blocked+1
                else
                    totals.executed=totals.executed+1
                    if status.result == "pass" then totals.passed=totals.passed+1 else totals.failed=totals.failed+1 end
                end
                table.insert(matrix.children,{addon=row.item.Id,subject=row.item.Path,result=status.result,
                    receipt=path.relative(path.join(claim.data,"validation",row.item.Path,claim.run,"result.json"),
                        path.join(claim.data,"validation",subjects[1],claim.run))})
            end
        end)
        assert(matrix.counts.passed == #selected,"incomplete guest matrix, inspect retained child receipts")
    end)
    return proof.close(ctx,claim,result)
end
