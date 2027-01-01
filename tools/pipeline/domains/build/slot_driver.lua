-- Called exclusively by core.slot -> core.build.run_slot. Never enter a
-- primary launcher or allocate a primary verification workspace from here.
local json = import("core.base.json", {anonymous=true})

local function module(ctx, name)
    return import("tools.pipeline." .. name,{rootdir=ctx.root, anonymous=true})
end

local function bind(ctx,e)
    local step = os.getenv("WRECKSHOP_VALIDATION_STEP")
    assert(step and #step == 64 and step:match("^[A-F0-9]+$"), "missing selected step digest")
    local primary = path.join(ctx.root,".data")
    -- The owner controller and Xmake are read-only bootstrap images. Their
    -- identities were recorded by the native supervisor before dispatch.
    local ledger = path.join(primary,"tmp/validation-lifecycle")
    local reader = module(ctx,"core.data")
    local active = reader.read(path.join(ledger,ctx.slot .. ".running.json"))
    local nonce = active.log:match("^" .. ctx.slot:gsub("%-","%%-") .. "%-step%-([a-f0-9]+)%.log$")
    assert(active.slot == ctx.slot and active.job == ctx.job and nonce and #nonce == 32, "invalid active step")
    local file = path.join(ledger, active.log .. ".request.json")
    local selected = reader.read(file)
    assert(e.files.file_hash(file) == step and selected.slot == ctx.slot and selected.job == ctx.job and
           selected.scopeSha == e.files.file_hash(path.join(ledger,ctx.slot..".scope.json")) and
           selected.git == e.git and selected.gitSha == e.files.file_hash(e.git) and
           selected.log == active.log, "changed selected step")
    local id = selected.helperId
    assert(type(id) == "string" and #id == 32 and id:match("^[0-9a-f]+$"), "invalid private helper identity")
    local owner = e.slot_bootstrap
    local folder = path.join(owner and owner.root or primary,"tmp",id)
    assert(os.isdir(folder) and not os.islink(folder), "missing or linked helper directory")
    local binary = path.join(folder,"wreckshop-build-helper" .. e.exe_suffix)
    local program = owner and owner.program or path.join(primary,"tools",e.packages.xmake.Directory,e.packages.xmake.Probe)
    assert(path.absolute(os.projectdir()) == ctx.root and path.absolute(os.programfile()) == program,
           "wrong Xmake program or selected checkout")
    local identity = e.files.file_hash(binary)
    assert(identity == selected.helperSha and selected.programSha == e.files.file_hash(program),
           "changed isolated driver or private helper")
    local function operation(kind,run,receipt)
        assert(not ctx.cancelled() and identity == e.files.file_hash(binary), "changed selected controller")
        local out = e.invoke(e,binary,{"slot-driver",ctx.root,json.encode({operation=kind,run=run,installSha=receipt})},
                             {envs={WRECKSHOP_VALIDATION_STEP=step}})
        return json.decode(out)
    end
    local request = operation("begin")
    assert(request.programSha == e.files.file_hash(program) and request.helperSha == identity and request.helperId == id and
           request.job == ctx.job and request.slot == ctx.slot and path.normalize(request.data) == path.normalize(ctx.data_root) and
           path.absolute(request.git) == path.absolute(e.git) and request.offline == true,
           "selected consumer identity changed")
    local raw = table.join({ctx.command},ctx.args or {})
    -- core.slot omits --offline from ctx.args, core.build always enforces it.
    for _, arg in ipairs(request.argv) do
        if arg == "--offline" then table.insert(raw,"--offline") end
    end
    local args = module(ctx,"core.slot").arguments(raw)
    assert(#args == #request.argv and table.concat(args,"\0") == table.concat(request.argv,"\0"),
           "wrong arguments for the active validation step")
    if ctx.command == "test-live-fixtures" then
        local started = path.join(ledger, active.log .. ".started.json")
        local finished = path.join(ledger, active.log .. ".finished.json")
        local cancelled = ctx.cancelled
        ctx.cancelled = function()
            return cancelled() or os.exists(finished) or os.islink(finished)
                or not os.isfile(started) or os.islink(started) or reader.read(started).step ~= step
        end
    end
    local workspace = ctx.command == "build" or ctx.command == "test"
    if workspace then
        e.private_slot = module(ctx,"domains.build.slot_private").bind(ctx,e,request,step,function()
            return operation("test-image")
        end)
    end
    return function(result)
        local run
        if workspace then
            run = assert(result.run,"missing selected workspace run")
            e.private_slot.complete(result)
        end
        local receipt
        if owner then
            local tools = module(ctx,"domains.build.slot_unix").active(ctx)
            assert(tools.xmake.path == program and tools.xmake.sha256 == request.programSha,
                   "changed selected Xmake binding")
            receipt = module(ctx,"domains.build.slot_install").record(ctx,e,request,step,result)
        end
        assert(request.programSha == e.files.file_hash(program),"changed selected Xmake")
        local marker = operation("finish",run,receipt)
        assert(marker.step == step and (not owner or marker.installSha == receipt),"incomplete isolated validation step")
        e.private_slot = nil
    end
end

local function task(ctx,work)
    local child = table.copy(ctx)
    child.inputs, child.work_dir = {},work
    child._launch_environment = nil
    return child
end

local function suites(ctx,e)
    local startup = ctx.command == "startup"
    local names = startup and {"launch-startup"} or {"layout","discovery"}
    local subject = startup and "experiences/blank/startup" or "workspace/discovery"
    assert((startup and ctx.subject == "blank") or (not startup and not ctx.subject), "invalid slot suite subject")
    local proof = module(ctx,"domains.build.proof")
    local registry, runner = module(ctx,"core.registry"),module(ctx,"core.runner")
    local claim = proof.claim(ctx,e,{subject})
    assert(claim.data == ctx.data_root, "non-slot suite claim")
    local record = proof.execute(ctx,e,claim,subject,function(entry,work)
        entry.inputPaths = {"tools/pipeline","tools/tests/suites","tools/tests/expected.json","xmake.lua",
                            "Cargo.toml","Cargo.lock",".cargo","experiences","game","addons","sdk"}
        if startup then
            table.insert(entry.inputPaths,"engine")
        else
            table.insert(entry.inputPaths,"markdowns")
        end
        entry.inputs = e.files.snapshot(ctx.root,entry.inputPaths)
        entry.suites = {}
        entry.counts = {expected=0,passed=0}
        for _, name in ipairs(names) do
            assert(not ctx.cancelled(), "cancelled before " .. name)
            local manifest = registry.read(path.join(ctx.root,"tools/tests/suites",name))
            local dir = path.join(work,name)
            assert(not os.exists(dir) and not os.islink(dir), "reused slot case directory")
            os.mkdir(dir)
            local child = task(ctx,dir)
            child.name, child.scope, child.coordinator = name,"suite",manifest.coordinator
            child.suite_dir, child.cases = manifest.suite_dir,manifest.cases
            entry.stage = name
            entry.counts.expected = entry.counts.expected + #child.cases
            local complete
            if not startup then complete = module(ctx,"domains.build.slot_metadata").bind(child,claim.run) end
            -- Invoke the real coordinator with the lease and data_root intact.
            -- runner.execute constructs primary contexts and cannot be used here.
            local result = runner.invoke(child)
            if complete then complete() end
            assert(not ctx.cancelled() and result.result == "pass" and #result.cases == #child.cases,
                   "incomplete isolated suite " .. name)
            entry.counts.passed = entry.counts.passed + #result.cases
            table.insert(entry.suites,result)
        end
        if startup then
            local build = path.join(work,"launch-startup/client-build")
            local receipt = module(ctx,"core.data").read(path.join(build,"inputs.json"))
            local digest = e.files.file_hash(path.join(build,"wreckshop" .. e.exe_suffix))
            assert(receipt.client == digest and entry.counts.passed == 40, "incomplete isolated startup")
            entry.build.artifacts = {wreckshop=digest}
        end
    end)
    return proof.close(ctx,claim,record)
end

local function fixtures(ctx,e)
    assert(ctx.offline and not ctx.subject and ctx.host == "windows" and ctx.host_arch == "x86_64",
           "Expected selected offline fixture suite")
    local manifest = module(ctx,"core.slot_producers").registration(ctx.root)
    local expected = #manifest.cases
    local work = e.files.unique(path.join(e.data,"testing/multiplayer/launch-fixtures"))
    local dir = path.join(work,"launch-fixtures")
    assert(not os.exists(dir) and not os.islink(dir), "Reused fixture suite directory")
    e.files.directory(dir)
    local child = task(ctx,dir)
    local run, step = path.filename(work), os.getenv("WRECKSHOP_VALIDATION_STEP")
    child.name, child.scope, child.run_id = manifest.name,"suite",run
    child.suite_dir, child.cases, child.coordinator = manifest.suite_dir,manifest.cases,manifest.coordinator
    local driver = table.copy(ctx.slot_driver)
    child.slot_driver = driver
    driver.fixture_lease = function(parent)
        assert(parent == child and parent.slot_driver == driver and parent.work_dir == dir and
               parent.run_id == run and parent.cancelled == ctx.cancelled and not ctx.cancelled() and
               step == e.envs.WRECKSHOP_VALIDATION_STEP and step == os.getenv("WRECKSHOP_VALIDATION_STEP"),
               "Inactive fixture suite claim")
        return step
    end
    local result, failure
    try {
        function()
            result = module(ctx,"core.runner").invoke(child)
            driver.fixture_lease(child)
        end,
        catch {function(err) failure = tostring(err) end}
    }
    driver.fixture_lease, driver.fixture_case, driver.fixture_cargo, driver.invoke_fixture = nil, nil, nil, nil
    if failure then raise("%s", failure) end
    assert(result.result == "pass" and #result.cases == expected, "Incomplete isolated launch fixtures")
    e.files.write_record(path.join(work,"result.json"),{run=run,slot=ctx.slot,job=ctx.job,step=step,
                         command=ctx.command,offline=true,suite=result.suite,cases=result.cases,result=result.result})
    return true
end

local function catalog(ctx,e)
    local dir = e.files.unique(path.join(e.data,"testing/catalog"))
    local child = task(ctx,dir)
    child.launch_record = {phase="catalog", processes={}}
    local success = module(ctx,"domains.launch.play").run(child,{offline=true},ctx.subject)
    assert(success == true and not child.cancelled(), "incomplete selected catalog")
    e.files.write_record(path.join(dir,"catalog.json"),child.launch_record)
    return true
end

function run(ctx)
    assert(ctx.slot_driver and ctx.slot_driver.isolated and ctx.slot_driver.task == "ws-slot" and
           ctx.slot and ctx.job and ctx.offline and not ctx.cancelled(), "inactive validation job")
    local cancelled = ctx.cancelled
    local plan = path.join(ctx.root,".data/tmp/validation-lifecycle",ctx.slot..".plan.json")
    local cancel = path.join(ctx.data_root,"CANCEL")
    ctx = table.copy(ctx)
    ctx.cancelled = function()
        if cancelled() or os.exists(plan) or os.islink(plan) or os.islink(cancel) then return true end
        return false
    end
    assert(not ctx.cancelled(),"validation slot is closing")
    local e = module(ctx,"core.build").env(ctx)
    assert(e.slot == ctx.slot and e.data == ctx.data_root and e.data == path.join(ctx.root,".data/tmp/validation-" .. ctx.slot),
           "validation requires the selected backend")
    local finish = bind(ctx,e)
    local result
    if ctx.command == "setup" or ctx.command == "doctor" then
        if e.slot_bootstrap then module(ctx,"domains.build.slot_install").preflight(ctx,ctx.command,e.slot_bootstrap.tools) end
        local observed = assert(module(ctx,"domains.build.installation").run(ctx,e), "selected toolchain incomplete")
        result = e.slot_bootstrap and {result="pass",exitCode=0,fingerprint=observed} or true
    elseif ctx.command == "test" or ctx.command == "build" then
        result = module(ctx,"domains.build.workspace").run(ctx,e)
    elseif ctx.command == "check" or ctx.command == "check-addon" then
        result = module(ctx,"domains.build.guests").run(ctx,e)
    elseif ctx.command == "layout" or ctx.command == "startup" then
        result = suites(ctx,e)
    elseif ctx.command == "test-live-fixtures" then
        result = fixtures(ctx,e)
    elseif ctx.command == "catalog" then
        result = catalog(ctx,e)
    else raise("unsupported slot consumer") end
    assert(result == true or (type(result) == "table" and result.result == "pass" and result.exitCode == 0),
           "missing or unsuccessful selected consumer result")
    finish(result)
    return result
end
