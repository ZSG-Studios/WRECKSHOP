-- One package, one ordered transaction: compiling a payload, checking its
-- identity, and observing a real worker start and terminal exchange are distinct.
local function lane(ctx, module)
    return import(module, {rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
end

local languages = {"rust","c","cpp","zig","odin","c3","assemblyscript","csharp","luau"}
local profiles = {csharp="dotnet",luau="luau"}
local payloads = {csharp="addon.wrkd", luau="addon.luac"}
local function validate(ctx, tools)
    local list = tools.read_json(path.join(ctx.root,"tools/pipeline/domains/build/catalog.json"))
    local suite = path.join(ctx.root,"tools/tests/suites/native-guests")
    local manifest = tools.read_json(path.join(suite,"suite.json"))
    assert(list.schema == 1 and #list.Targets == 9 and #list.wire == 51 and manifest.name == "native-guests" and
           manifest.schema == 1 and manifest.coordinator == "run.lua" and #manifest.cases == 9,"Guest inventory differs")
    for i=1,51 do
        local expected = i <= 16 and "V" .. i or "R" .. (i - 16)
        assert(list.wire[i] == expected, "Guest catalog differs at " .. expected)
    end
    local index = {}
    for i, lang in ipairs(languages) do
        local id = lang .. "-shared-abi-v2"
        local entry, target = manifest.cases[i],list.Targets[i]
        local label = "native-guests/" .. id .. " [" .. entry.file .. "]"
        assert(not ctx.cancelled() and entry.id == id and entry.file == "cases/" .. id .. ".json",label)
        local row = tools.read_json(path.join(suite,entry.file))
        local source = "addons/" .. lang .. "/movement/tests/validation.toml"
        assert(row.id == id and row.source == source and row.language == lang and row.profile == (profiles[lang] or "direct")
            and row.addon == "movement-" .. lang and row.suite == "movement-abi-v2" and target.Id == lang and
            target.Profile == row.profile and target.File == payloads[lang],label .. " SDK binding differs")
        index[lang] = {row=row,target=target,file=entry.file}
    end
    return index
end

local function package_inputs(ctx,tools,entry)
    local row, target = entry.row,entry.target
    local prefix = "addons/" .. row.language .. "/movement"
    local function manifest(name, expected)
        local file = path.join(ctx.root,prefix,name)
        assert(os.isfile(file) and not os.islink(file),"Missing " .. file)
        for _, line in ipairs(tools.lines(io.readfile(file))) do
            if line:find("%S") and not line:find("^%s*#") then
                local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
                assert(key and expected[key] == value,"Wrong or duplicate declaration in " .. file)
                expected[key] = nil
            end
        end
        assert(table.empty(expected),"Missing declaration in " .. file)
    end
    manifest("tests/validation.toml",{suite='"movement-abi-v2"'})
    manifest("addon.toml",{id='"' .. row.addon .. '"',version='"0.1.0"',language='"' .. row.language .. '"',
        shared='"shared/src"',client='"client/profile.toml"',server='"server/profile.toml"'})
    manifest("client/profile.toml",{realm='"client"',module='"shared/src"'})
    local server = {realm='"server"',module='"shared/src"'}
    if row.language == "rust" then server.requests = '["movement", "read_x", "contact"]' end
    manifest("server/profile.toml",server)
    local expected = {["addon.toml"]=true,["client/profile.toml"]=true,["server/profile.toml"]=true,
                      ["tests/validation.toml"]=true}
    for _, file in ipairs(target.Sources) do expected["shared/src/" .. file] = true end
    local buildfiles = import("files",{rootdir=path.join(ctx.root,"tools/pipeline/domains/build"),anonymous=true})
    for _, file in ipairs(buildfiles.entries(path.join(ctx.root,prefix))) do
        assert(expected[file] and os.filesize(path.join(ctx.root,prefix,file)) > 0,row.addon .. " unexpected or empty file " .. file)
        expected[file] = nil
    end
    assert(table.empty(expected),row.addon .. " missing guest source")
    local inputs = {prefix,"sdk","game/runtime/bindings","game/runtime/addon-worker","Cargo.toml","Cargo.lock",
        ".cargo","tools/pipeline/domains/backlog","tools/pipeline/domains/build","tools/pipeline/core",
        "tools/pipeline/backends/" .. ctx.host,"tools/tests/suites/native-guests","tools/tests/suites/native-abi"}
    if row.language == "csharp" then
        inputs = table.join(inputs,{"tools/addons/dotnet/bindings.proj","tools/addons/dotnet/pack/src",
                                   "tools/addons/dotnet/pack/Cargo.toml"})
    end
    return tools.snapshot(ctx,inputs)
end

local function worker(ctx,tools)
    local json = import("core.base.json",{anonymous=true})
    local triple = assert(tools.build_env(ctx).target_triple,"No worker target")
    local dir = path.join(ctx.root,".data/build/native-tests",triple,"abi-worker")
    local file = path.join(dir,triple,"debug","wreckshop-worker" .. tools.host(ctx).exe_suffix)
    local out = tools.checked(ctx,"cargo",{"build","--locked","--offline","--frozen","--message-format=json",
        "-p","wreckshop-worker","--bin","wreckshop-worker","--target",triple,"--target-dir",dir},"build-abi-worker")
    local artifact, finished
    for _, line in ipairs(tools.lines(out)) do
        if line:sub(1,1) == "{" then
            local item = json.decode(line)
            if item.reason == "build-finished" then
                assert(not finished and item.success == true,"Unsuccessful worker build")
                finished = true
            elseif item.reason == "compiler-artifact" and item.target.name == "wreckshop-worker" then
                assert(not artifact and not finished and item.profile.test == false and #item.features == 0 and
                       table.concat(item.target.kind,",") == "bin" and
                       path.absolute(item.target.src_path,ctx.root) == path.join(ctx.root,"game/runtime/addon-worker/src/main.rs") and
                       path.absolute(item.executable,ctx.root) == file,"Worker executable provenance differs")
                artifact = true
            end
        end
    end
    assert(artifact and finished,"Missing worker build evidence")
    assert(os.isfile(file) and not os.islink(file) and os.filesize(file) > 0,"Worker executable unavailable after build")
    return file,tools.sha256(file)
end

local function fixture(ctx,tools,entry,exe,worker_hash,engine)
    local row = entry.row
    local dir = path.join(ctx.work_dir,row.id)
    local label = ctx.name .. "/" .. row.id .. " [" .. row.source .. "]"
    assert(not ctx.cancelled() and not os.exists(dir) and not os.islink(dir),label .. " cancelled or already exists")
    os.mkdir(dir)
    local result = path.join(dir,"result.json")
    local receipt = {schema=1, suite=ctx.name, scope=ctx.scope, source=row.source, addon=row.addon,
        language=row.language,profile=row.profile,host=ctx.host,target=ctx.target,arch=ctx.target_arch,
        run=path.filename(path.directory(ctx.work_dir)),started=os.time(),engine_sha256=engine,worker_sha256=worker_hash,entered=false,result="incomplete",expected=51}
    tools.write_json(path.join(dir,"request.json"),receipt)
    local task = "worker-" .. row.language
    local logs = path.join(ctx.work_dir,"native-logs",task)
    try {
        function ()
            local before = package_inputs(ctx,tools,entry)
            receipt.inputs_sha256 = before
            ctx.backlog_producers = {}
            local module, payload = lane(ctx,"guest_compile").compile(ctx,tools,entry.target,dir)
            receipt.producers,ctx.backlog_producers = ctx.backlog_producers,nil
            assert(type(receipt.producers) == "table" and not table.empty(receipt.producers),"Missing guest tool evidence")
            receipt.module,receipt.artifact = module,payload
            receipt.module_sha256,receipt.artifact_sha256 = tools.sha256(module),tools.sha256(payload)
            local function stable()
                assert(os.isfile(exe) and not os.islink(exe),"Worker executable unavailable for guest verification")
                assert(tools.sha256(exe) == worker_hash and tools.sha256(module) == receipt.module_sha256 and
                    tools.sha256(payload) == receipt.artifact_sha256 and before == package_inputs(ctx,tools,entry),
                    "Worker, module, payload or inputs changed")
            end
            stable()
            local args = {"--check-addon",row.profile,module}
            if row.profile ~= "direct" then args[#args+1] = payload end
            receipt.log = path.join(logs,"stdout.log")
            local stdout,stderr = tools.checked(ctx,exe,args,task,{cwd=dir,timeout=600000})
            local status = tools.read_json(path.join(logs,"exit.json"))
            assert(status.started == true and status.exit_code == 0 and status.timed_out == false,"Missing worker exit")
            receipt.entered,receipt.timed_out = status.started,status.timed_out
            receipt.process_sha256 = tools.process_proof(logs)
            receipt.log_sha256 = tools.sha256(receipt.log)
            receipt.exit_code = 0
            stable()
            assert(stderr == "" and receipt.log_sha256 == tools.digest(stdout),"Inconsistent worker streams")
            lane(ctx,"abi").check_guest(tools.lines(stdout))
            receipt.passed,receipt.executed,receipt.result = 51,51,"pass"
        end,
        catch {function (reason)
            local exitfile = path.join(logs,"exit.json")
            if os.isfile(exitfile) then
                local observed = tools.read_json(exitfile)
                receipt.entered,receipt.exit_code,receipt.timed_out = observed.started == true,observed.exit_code,observed.timed_out
            end
            if receipt.log and os.isfile(receipt.log) then receipt.log_sha256 = tools.sha256(receipt.log) end
            receipt.result,receipt.finished,receipt.error = "fail",os.time(),tostring(reason)
            tools.write_json(result,receipt)
            raise("%s failed: %s",label,tostring(reason))
        end}
    }
    receipt.finished = os.time()
    tools.write_json(result,receipt)
    receipt.receipt, receipt.receipt_sha256 = result,tools.sha256(result)
    return receipt
end

-- Rebind each retained child to its exact worker streams, original compiler
-- evidence and payload. Focused ABI replay consumes these files read-only.
local function verify_child(ctx,tools,entry,matrix,row,after)
    local lang,id = entry.row.language,entry.row.id
    local label = ctx.name .. "/" .. id .. " [" .. entry.row.source .. "]"
    local dir = path.join(ctx.work_dir,id)
    local logs = path.join(ctx.work_dir,"native-logs","worker-" .. lang)
    local modules = {csharp="managed/dotnet.wasm",luau="luau.wasm"}
    for _,folder in ipairs({dir,path.directory(logs),logs}) do
        assert(os.isdir(folder) and not os.islink(folder),label .. " missing or linked evidence directory")
    end
    assert(row.language == lang and row.source == entry.row.source and row.addon == entry.row.addon and
           row.profile == entry.row.profile and row.suite == ctx.name and row.scope == (matrix.scope or ctx.scope) and
           row.run == path.filename(path.directory(ctx.work_dir)) and row.host == ctx.host and
           row.target == ctx.target and row.arch == ctx.target_arch and row.worker_sha256 == matrix.worker_sha256 and
           row.module == path.join(dir,modules[lang] or "addon.wasm") and not os.islink(path.directory(row.module)) and
           row.artifact == path.join(dir,payloads[lang] or "addon.wasm") and row.receipt == path.join(dir,"result.json") and
           row.log == path.join(logs,"stdout.log") and row.finished >= row.started and row.started >= after and
           row.finished <= (matrix.finished or os.time()) and row.schema == 1 and row.entered == true and
           row.result == "pass" and row.exit_code == 0 and row.timed_out == false and row.expected == 51 and
           row.executed == 51 and row.passed == 51,label .. " incomplete or displaced child")
    assert(tools.sha256(row.receipt) == row.receipt_sha256 and tools.sha256(row.module) == row.module_sha256 and
           tools.sha256(row.artifact) == row.artifact_sha256 and row.inputs_sha256 == package_inputs(ctx,tools,entry),
           label .. " changed inputs, receipt, module or payload")
    local saved = tools.read_json(row.receipt)
    for key,value in pairs(row) do
        if key ~= "receipt" and key ~= "receipt_sha256" and key ~= "producers" then
            assert(value == saved[key],label .. " receipt mismatch " .. key)
        end
    end
    local function exit_record(location)
        local status = tools.read_json(path.join(location,"exit.json"))
        assert(status.started == true and status.exit_code == 0 and status.timed_out == false and
               status.start_time >= row.started and status.start_time <= status.finished and
               status.finished <= row.finished,label .. " inconsistent native process result")
    end
    assert(type(row.producers) == "table" and not table.empty(row.producers) and
           type(saved.producers) == "table" and not table.empty(saved.producers),label .. " no compiler evidence")
    for name,hash in pairs(row.producers) do
        assert(name:match("^[%w_.-]+$") and not name:find("..",1,true) and hash == saved.producers[name],
               label .. " displaced producer")
        local folder = path.join(path.directory(logs),name)
        assert(not os.islink(folder) and tools.process_proof(folder) == hash,
               label .. " changed compiler record")
        exit_record(folder)
        saved.producers[name] = nil
    end
    assert(table.empty(saved.producers) and tools.sha256(row.receipt) == row.receipt_sha256,label .. " compiler set changed")
    exit_record(logs)
    assert(tools.process_proof(logs) == row.process_sha256,label .. " changed worker invocation")
    local output = io.readfile(row.log,{encoding="binary"})
    assert(tools.sha256(row.log) == row.log_sha256 and tools.digest(output) == row.log_sha256 and
           io.readfile(path.join(logs,"stderr.log"),{encoding="binary"}) == "",label .. " changed worker streams")
    lane(ctx,"abi").check_guest(tools.lines(output))
end

function verify(ctx,matrix,selection)
    local tools = lane(ctx,"common")
    local index,requested = validate(ctx,tools),selection or languages
    local after,engine = matrix.started or 0,tools.engine(ctx)
    assert(#matrix.guests == #requested and #requested > 0,"Guest evidence count differs")
    for i,lang in ipairs(requested) do
        assert(not ctx.cancelled(),ctx.name .. "/" .. lang .. " cancelled while checking evidence")
        assert(matrix.guests[i].engine_sha256 == engine,"Guest engine inputs changed for " .. lang)
        verify_child(ctx,tools,index[lang],matrix,matrix.guests[i],after)
        after = matrix.guests[i].finished
    end
end

function collect(ctx, selection, matrix)
    local tools = lane(ctx,"common")
    tools.host(ctx)
    local index, requested = validate(ctx,tools),selection or languages
    local seen, prepared = {},{}
    assert(#requested > 0,"No guest fixture selected")
    for _, id in ipairs(requested) do
        local entry = assert(index[id],"Unknown native guest " .. id)
        assert(not seen[id] and not ctx.cancelled(),ctx.name .. "/" .. entry.row.id .. " repeated or cancelled")
        prepared[id] = package_inputs(ctx,tools,entry)
        seen[id] = true
    end
    local engine = tools.engine(ctx)
    local exe, digest = worker(ctx,tools)
    local result = {worker_sha256=digest,scope=ctx.scope,started=os.time(),guests={}}
    -- Retain completed rows even if the next guest never reaches the worker.
    if matrix then matrix.guests, matrix.worker_sha256 = result.guests, digest end
    for i, id in ipairs(requested) do
        local entry = index[id]
        assert(prepared[id] == package_inputs(ctx,tools,entry),"Guest inputs changed during worker build " .. id)
        result.guests[i] = fixture(ctx,tools,entry,exe,digest,engine)
        if ctx.name == "native-guests" and ctx.on_case then
            ctx.on_case({id=entry.row.id,file=entry.file,result="pass"})
        end
    end
    assert(#result.guests == #requested and tools.sha256(exe) == digest,"Incomplete or stale guest run")
    result.finished = os.time()
    verify(ctx,result,requested)
    return result
end

function run(ctx)
    local tools = lane(ctx,"common")
    local selected = {}
    assert(ctx.name == "native-guests" and (ctx.scope == "suite" or ctx.scope == "case") and
           #ctx.cases == (ctx.scope == "suite" and 9 or 1),"Invalid SDK fixture selection")
    for key,value in pairs(ctx.inputs) do
        assert(tools.option(key,value,ctx) or (key == "GuestToolRecords" and tools.guest_records(ctx,value)) or (key == "Rebuild" and type(value) == "boolean") or
            (key == "RunLabel" and type(value) == "string" and #value <= 40 and value:match("^[a-z0-9][a-z0-9%-]*$")
             and not value:match("%-%-") and not value:match("%-$")) or
            (key == "KeepRuns" and type(value) == "number" and value >= 1 and value <= 2147483647 and value%1 == 0),
            "Invalid SDK input " .. tostring(key))
    end
    for i, entry in ipairs(ctx.cases) do
        local lang = entry.id:match("^([a-z0-9]+)%-shared%-abi%-v2$")
        assert(lang and entry.file == "cases/" .. entry.id .. ".json" and (ctx.scope == "case" or languages[i] == lang)
            and not ctx.cancelled(),ctx.name .. "/" .. entry.id .. " cancelled or displaced")
        selected[i] = lang
    end
    tools.write_json(path.join(ctx.work_dir,"guest-selection.json"),{languages=selected,scope=ctx.scope,
                     fresh_build=true,rebuild_requested=ctx.inputs.Rebuild == true,
                     label=ctx.inputs.RunLabel,keep_runs=ctx.inputs.KeepRuns or 5})
    local result = collect(ctx,selected)
    local cases = {}
    for i, entry in ipairs(ctx.cases) do
        local child = result.guests[i]
        assert(child.language == selected[i] and child.entered and child.result == "pass" and
               child.receipt_sha256 == tools.sha256(child.receipt) and child.log_sha256 == tools.sha256(child.log),
               "Unproven guest " .. entry.id .. " [" .. entry.file .. "]")
        cases[i] = {id=entry.id,file=entry.file,result="pass"}
    end
    tools.write_json(path.join(ctx.work_dir,"guests.json"),result)
    return {suite=ctx.name,scope=ctx.scope,result="pass",cases=cases}
end
