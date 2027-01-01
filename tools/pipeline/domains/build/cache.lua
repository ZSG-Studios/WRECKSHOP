local function module(ctx,name)
    return import("tools.pipeline.domains."..name,{rootdir=ctx.root,anonymous=true})
end

local function rejected(action,field)
    local message
    try {action,catch {function(err) message=tostring(err) end}}
    assert(message and message:find("Receipt lacks a required field: build."..field,1,true),"unexpected result for missing "..field)
end

local function runtime(ctx,spec,dir)
    local keys = module(ctx,"build.freshness")
    local function put(relative)
        local file = path.join(dir,relative)
        os.mkdir(path.directory(file))
        io.writefile(file,"control")
    end
    for _,profile in ipairs({"luau","dotnet"}) do
        for _,input in ipairs(keys.runtime_inputs(ctx.host,profile)) do
            if input == ".cargo" or input == "tools/addons/dotnet/pack" or input:match("^sdk/runtimes/") then
                local name = input == ".cargo" and "config.toml" or input == "tools/addons/dotnet/pack" and "Cargo.toml" or "adapter.cpp"
                put(input.."/"..name)
            else put(input) end
        end
    end
    local function vm() return keys.runtime(ctx,dir,"luau",{wasi="fixture"}) end
    local function managed(rust,wasi)
        return keys.runtime(ctx,dir,"dotnet",{rust=rust or "control",wasi=wasi or "sdk-35-control"})
    end
    local before,net = vm(),managed()
    if spec.rename then
        assert(spec.rename == "adapter.cpp.old" and spec.source == "sdk/runtimes/luau/adapter.cpp","invalid rename")
        local file = path.join(dir,spec.source)
        os.mv(file,file..".old")
        assert(before ~= vm() and net == managed(),"filename must invalidate only the Luau reactor")
        os.mv(file..".old",file)
    else
        assert(spec.pin == "rust" and #spec.inputs == 4 and net ~= managed("other"),"missing Rust toolchain input")
        assert(spec.wasiPin == "wasi" and net ~= managed(nil,"sdk-35-changed") and
            net == managed("control","sdk-35-control") and before == vm(),"managed cache ignored the changed WASI SDK marker")
        for _,name in ipairs(spec.inputs) do
            local file = path.join(dir,name)
            assert(io.readfile(file) == "control","unexpected source")
            io.writefile(file,"replacement")
            assert(before == vm() and net ~= managed(),"managed cache ignored " .. name)
            io.writefile(file,"control")
            assert(net == managed(),"restored managed input stayed stale")
        end
    end
    assert(before == vm() and net == managed(),"runtime cache did not recover")
end

local function guest(ctx,spec,dir)
    local evidence = module(ctx,"verification.discovery.evidence")
    local keys = module(ctx,"build.freshness")
    local inventory = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true}).read(path.join(ctx.root,"tools/tests/expected.json"))
    local item
    for _,row in ipairs(inventory.Packages) do if row.Id == "movement-rust" then item=row end end
    local receipt = {addon=item.Id,inputRecordSha256=evidence.record(inventory,item.Id),inputPaths=keys.guest_inputs(ctx,item)}
    for _,name in ipairs(spec.inputs or {"addons/rust/movement/addon.toml"}) do
        assert(os.isfile(path.join(ctx.root,name)) and name:match("^[%w_./%-]+$") and not name:find("..",1,true),"unknown input")
        local file = path.join(dir,name)
        os.mkdir(path.directory(file))
        io.writefile(file,"control")
    end
    for _,name in ipairs(receipt.inputPaths) do
        local file = path.join(dir,name)
        if not os.exists(file) then os.mkdir(path.directory(file)); io.writefile(file,"control") end
    end
    receipt.inputs = evidence.snapshot(dir,receipt.inputPaths)
    local function state() return keys.state(ctx,dir,receipt,inventory) end
    assert(state() == "current","control starts stale")
    if spec.controls then
        local cases
        for _,row in ipairs(inventory.Suites) do if row.Id == "worker-abi" then cases=row.Cases end end
        assert(#spec.controls == 2,"missing order control")
        for _,control in ipairs(spec.controls) do
            local a,b
            for i,id in ipairs(cases) do if id==control[1] then a=i elseif id==control[2] then b=i end end
            assert(a and b,"missing frozen worker case")
            cases[a],cases[b] = cases[b],cases[a]
            assert(state() == control[3],"unexpected wire freshness")
            cases[a],cases[b] = cases[b],cases[a]
        end
    else
        assert(#spec.inputs == 5,"missing guest dependency control")
        for _,name in ipairs(spec.inputs) do
            assert(receipt.inputs[name],"missing worker input "..name)
            io.writefile(path.join(dir,name),"changed")
            assert(state() == "stale: "..name,"guest remained current after "..name)
            io.writefile(path.join(dir,name),"control")
        end
    end
    assert(state() == "current","restored guest stayed stale")
end

local function publication(ctx,dir,split,outcome)
    local files = module(ctx,"build.files")
    local producer = module(ctx,"build.guests")
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    files.directory(dir)
    local products,previous = {},{}
    local function artifact(name)
        local source, destination = path.join(dir,"new-"..name),path.join(dir,name)
        io.writefile(source,"new "..name)
        io.writefile(destination,"old "..name)
        local sha = files.file_hash(source)
        previous[destination] = files.file_hash(destination)
        table.insert(products,{source=source,destination=destination,sha256=sha})
        return sha
    end
    local payload = artifact("payload.wasm")
    local reactor = split and artifact("reactor.wasm") or payload
    local stamp = path.join(dir,"portable.json")
    local parked = path.join(stamp,"prior")
    if outcome == "occupied" then
        files.directory(stamp)
        io.writefile(parked,"occupied stamp")
    else
        files.write_record(stamp,{inputs="old"})
        previous[stamp] = files.file_hash(stamp)
    end
    local metadata = {inputs="current",runtime=split and "fixture-reactor" or "direct",module=reactor,payload=payload}
    local observed, failure
    try {
        function()
            producer.publish_export(files,dir,products,stamp,metadata,function()
                local row = data.read(stamp)
                assert(row.inputs == metadata.inputs and row.runtime == metadata.runtime and
                    row.module == reactor and row.payload == payload,"guest stamp differs")
                assert(files.file_hash(path.join(dir,"payload.wasm")) == payload and
                    (not split or files.file_hash(path.join(dir,"reactor.wasm")) == reactor),
                    "published guest artifacts differ")
                observed = true
                if outcome == "rollback" then raise("fixture refuses published set") end
            end)
        end,
        catch {function(err) failure = tostring(err) end}
    }
    if outcome == "pass" then
        assert(observed and not failure,"guest publication did not complete")
    elseif outcome == "occupied" then
        assert(not observed and failure and failure:find("invalid build destination",1,true) and
            io.readfile(parked) == "occupied stamp","occupied stamp did not refuse publication")
    else
        assert(observed and failure and failure:find("fixture refuses published set",1,true),
            "guest transaction did not reach the forced failure")
    end
    if failure then
        for file,sha in pairs(previous) do assert(files.file_hash(file) == sha,"prior guest publication changed") end
    end
end

local function workspace_helper_publication(ctx,workspace,spec,dir)
    local files = module(ctx,"build.files")
    assert(spec.prior ~= spec.candidate and type(spec.refusal) == "string","invalid workspace helper fixture")
    for _,name in ipairs({"rollback","success"}) do
        local work = path.join(dir,name)
        files.directory(work)
        local source = path.join(work,"candidate")
        local destination = path.join(work,"published-helper")
        io.writefile(source,spec.candidate,{encoding="binary"})
        io.writefile(destination,spec.prior,{encoding="binary"})
        local prior = files.file_hash(destination)
        local candidate = files.file_hash(source)
        local product = {source=source,destination=destination,sha256=candidate}
        local expected = {sha256=candidate}
        local entry = {build={}}
        local observed, failure
        try {
            function()
                workspace.publish_helper(files,entry,work,product,function (installed)
                    assert(not observed and installed == destination and
                        files.file_hash(installed) == candidate and
                        io.readfile(installed,{encoding="binary"}) == spec.candidate,
                        "verifier did not see the installed candidate")
                    observed = files.file_hash(installed)
                    if name == "rollback" then raise("%s",spec.refusal) end
                    return expected
                end)
            end,
            catch {function(err) failure = tostring(err) end}
        }
        local after = files.file_hash(destination)
        assert(observed == candidate,"workspace helper did not reach verification after replacement")
        if name == "rollback" then
            assert(failure and failure:find(spec.refusal,1,true) and after == prior and
                io.readfile(destination,{encoding="binary"}) == spec.prior and entry.build.privateHelper == nil,
                "refused workspace helper changed the previous publication or bound success")
        else
            assert(not failure and after == candidate and entry.build.privateHelper == expected and
                entry.build.privateHelper.sha256 == after,"accepted workspace helper did not bind the installed bytes")
        end
        files.write_record(path.join(work,"publication.json"),{
            priorSha256=prior,verifiedSha256=observed,afterSha256=after,
            refusal=failure and spec.refusal or nil,helperReceipt=entry.build.privateHelper})
    end
end

local function check(ctx,row,spec,dir)
    assert(spec.schema == 1 and spec.id == row.id and os.isfile(path.join(ctx.root,spec.source)),"wrong cache source")
    local workspace = module(ctx,"build.workspace")
    if row.id == "workspace-packer" then
        local entry = {build={}}
        local value = ("AB"):rep(32)
        workspace.products(ctx,entry,function() return value end)
        assert(entry.build.artifacts[spec.required] == value,"packer missing from workspace output")
        rejected(function()
            workspace.products(ctx,entry,function(name) if name ~= spec.required then return value end end)
        end,"artifacts")
        assert(entry.build.artifacts[spec.required] == "missing: not built","missing packer was discarded")
    elseif row.id == "workspace-helper-publication" then
        workspace_helper_publication(ctx,workspace,spec,dir)
    elseif row.id == "steam-catalog" then
        for i=1,2 do
            local args,catalog,features = workspace.arguments(true,i==2)
            assert(features == (i==2 and "default,steam" or "default"),"wrong workspace features")
            assert((table.concat(args," "):find("wreckshop/steam",1,true) ~= nil) == (i==2),"Steam propagation differs")
            assert(table.concat(catalog," ") == spec.commands[i],"catalog flags crossed Cargo separator")
        end
    elseif row.id == "guest-tool-failure" then
        local guest,proof = module(ctx,"build.guest_tools"),module(ctx,"build.proof")
        local task = {root=path.join(dir,"checkout"),work_dir=path.join(dir,"work")}
        guest.managed_selection(task)
        io.writefile(path.join(dir,"global.json"),"{}")
        local refused
        try {
            function() guest.managed_selection(task) end,
            catch {function(err) refused=tostring(err):find("External SDK selection",1,true) end}
        }
        assert(refused,"managed cache accepted a caller-selected SDK")
        assert(#spec.controls == 2,"missing tool failure control")
        for _,case in ipairs(spec.controls) do
            local entry = {build={compiler="stub",linker="stub"}}
            local export = path.join(dir,case.language..".wasm")
            io.writefile(export,"prior")
            rejected(function()
                guest.build(proof,entry,function()
                    entry.build[case.required]="missing: stub has no tool"
                    return true
                end,function() io.writefile(export,"replacement") end)
            end,case.required)
            assert(io.readfile(export)=="prior" and entry.build[case.required]=="missing: stub has no tool","tool failure changed guest")
        end
    elseif row.id == "guest-publication-success" then
        publication(ctx,path.join(dir,"direct"),false,"pass")
        publication(ctx,path.join(dir,"split"),true,"pass")
    elseif row.id == "guest-publication-stamp-refused" then
        publication(ctx,dir,true,"occupied")
    elseif row.id == "guest-publication-rollback" then
        publication(ctx,dir,true,"rollback")
    elseif row.id == "runtime-rename" or row.id == "managed-packer-inputs" then runtime(ctx,spec,dir)
    elseif row.id == "index-only-diff" then
        local evidence = module(ctx,"build.freshness")
        local root = path.join(dir,"repository")
        local profile = table.copy(ctx)
        profile.command = "doctor"
        local e = module(ctx,"build.environment").resolve(profile)
        local function git(...)
            return e.invoke(e,e.git,{"-C",root,"-c","core.autocrlf=false","-c","user.name=control",
                "-c","user.email=control@example.invalid","-c","core.hooksPath="..path.join(dir,"no-hooks"),...})
        end
        local function diff() return evidence.diff(e,root) end
        local function stage()
            git("add","--",spec.item)
        end
        assert(spec.item == "control.txt","wrong Git fixture")
        os.mkdir(root)
        git("init","-q")
        io.writefile(path.join(root,spec.item),"control")
        stage()
        git("commit","-q","-m","control")
        local clean = diff()
        local file = path.join(root,spec.item)
        local content = io.readfile(file,{encoding="binary"})
        io.writefile(file,"index only")
        stage()
        io.writefile(file,content,{encoding="binary"})
        assert(clean ~= diff(),"staged-only change was ignored")
        stage()
        assert(clean == diff(),"restored index stayed stale")
    elseif row.id:match("^worker%-") then
        import("streams",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row.id,dir)
    elseif row.id == "guest-wire-order" or row.id == "guest-abi-inputs" then guest(ctx,spec,dir)
    else raise("unknown cache case %s",row.id) end
    return true
end

function verify(ctx)
    assert(table.empty(ctx.inputs) and #ctx.cases == (ctx.scope=="suite" and 19 or 1),"unexpected cache selection")
    return module(ctx,"build.suite").run(ctx,check)
end
