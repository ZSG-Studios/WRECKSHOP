local replay = {}
local modules = {["gameplay-movement"]="movement",["gameplay-trace"]="trace",["gameplay-variants"]="variants"}

-- Cargo nests its longest paths below the target. Keep each ordinary Windows
-- reader target short, beside its suite, and named by its own selection.
local ordinary_targets = {["gameplay-rejoin"]="r", ["gameplay-replacement"]="p"}

local function ordinary_reader_target(ctx)
    local prefix = assert(ordinary_targets[ctx.name], "wrong ordinary reader producer")
    assert(type(ctx.run_id) == "string" and ctx.run_id:match("^[%w%-]+$"),
           "missing ordinary reader run identity")
    local function directory(dir)
        assert(os.isdir(dir) and not os.islink(dir), "missing or linked reader directory " .. dir)
        return dir
    end
    local run = ctx.root
    for _, leaf in ipairs({".data","validation","verification",ctx.run_id}) do
        run = directory(path.join(run,leaf))
    end
    local work = directory(ctx.work_dir)
    local selection = path.filename(work):match("^([1-9]%d*)%-" .. ctx.name:gsub("%-","%%-") .. "$")
    local name
    if selection then
        assert(work == path.join(run,selection .. "-" .. ctx.name), "wrong ordinary reader work root")
        name = prefix .. selection
    else
        local group = path.directory(work)
        local suite = path.directory(group)
        selection = path.filename(suite):match("^([1-9]%d*)%-launch%-fixtures$")
        assert(ctx.name == "gameplay-rejoin" and selection and ctx.scope == "suite"
               and suite == path.join(run,selection .. "-launch-fixtures")
               and group == path.join(directory(suite),"rejoin-plans-and-receipts")
               and work == path.join(directory(group),"1"), "wrong nested rejoin work root")
        name = "rn" .. selection .. "-1"
    end
    local target = path.join(run,name)
    assert(not os.exists(target) and not os.islink(target), "reused or linked ordinary reader target")
    return target
end

-- A tool can write a path that a later child cannot open. MAX_PATH includes the
-- terminator, and UTF-8 bytes never undercount UTF-16 units.
local function check_path_lengths(target)
    for _, file in ipairs(os.filedirs(path.join(target,"**"))) do
        local full = path.absolute(file)
        assert(#full < 260, "reader path exceeds the Windows limit: " .. #full .. " " .. full)
    end
end

local function build_reader(ctx,dir,core,data)
    assert(not os.getenv("WRECKSHOP_FIXTURE_TASK") and not os.getenv("WRECKSHOP_FIXTURE_RUN"),
        "native reader does not accept a legacy fixture slot")
    local selected_target
    if ctx.slot then
        assert(ctx.name == "gameplay-rejoin", "wrong isolated replay producer")
        local fixtures = import("tools.pipeline.domains.launch.fixtures", {rootdir=ctx.root, anonymous=true})
        fixtures.isolated_producer_root(ctx)
        assert(type(ctx.fixture_native_target) == "function", "missing isolated reader target binding")
        selected_target = ctx.fixture_native_target()
        assert(type(selected_target) == "string" and path.is_absolute(selected_target),
               "invalid isolated reader target")
    else
        assert(not os.getenv("WRECKSHOP_VALIDATION_SLOT"), "native reader requires an admitted workspace")
    end
    local platform = import("platform",{rootdir=core,anonymous=true})
    local host = platform.resolve(ctx.root,ctx.host,ctx.host,ctx.host_arch,ctx.host_arch)
    assert(host.can_execute, "cannot run observed evidence reader on this host")
    local build = import("build",{rootdir=core,anonymous=true})
    -- The replay tool runs on the host even when the recorded subject has another target.
    local tool = {root=ctx.root, host=ctx.host, host_arch=ctx.host_arch,target=ctx.host,target_arch=ctx.host_arch,
                  work_dir=ctx.work_dir,offline=true,inputs=ctx.inputs,cancelled=ctx.cancelled,command="build",args={}}
    if ctx.slot then
        tool.command, tool.slot, tool.job = ctx.command, ctx.slot, ctx.job
        tool.data_root, tool.slot_driver = ctx.data_root, ctx.slot_driver
    end
    local env = build.env(tool)
    local triple = assert(env.target_triple,"missing Rust host triple")
    local output = path.join(ctx.work_dir,"native")
    local target = selected_target or output
    local ordinary = not ctx.slot and ctx.host == "windows"
    if ordinary then target = ordinary_reader_target(ctx) end
    local manifest = path.join(dir,"native/Cargo.toml")
    assert(not os.exists(output) and not os.islink(output), "reused reader output")
    local compiler,linker = hash.sha256(env.rustc),hash.sha256(env.linker)
    assert(compiler and linker and not ctx.cancelled(), "missing tools or cancelled build")
    local args = {"build","--offline","--locked","--manifest-path",manifest,"--target",triple,
                  "--target-dir",target,"--bin","ws-gameplay-evidence","--message-format=json","--color","never"}
    local stdout,stderr = build.cargo(tool,args,{curdir=ctx.root})
    assert(type(stdout) == "string" and type(stderr) == "string", "incomplete Cargo streams")
    if ordinary then check_path_lengths(target) end
    if target ~= output then
        os.mkdir(output)
        assert(os.isdir(output) and not os.islink(output), "missing reader evidence directory")
    end
    io.writefile(path.join(output,"cargo.jsonl"),stdout,{encoding="binary"})
    io.writefile(path.join(output,"cargo.stderr"),stderr,{encoding="binary"})
    local image = path.join(target,triple,"debug","ws-gameplay-evidence" .. host.exe_suffix)
    local finished,found = false,false
    for line in stdout:gmatch("[^\r\n]+") do
        local message = data.decode(line,"reader build output")
        assert(not finished,"unexpected message after Cargo completion")
        if message.reason == "build-finished" then
            assert(message.success == true)
            finished = true
        elseif message.reason == "compiler-artifact" and message.target.name == "ws-gameplay-evidence" then
            assert(not found and message.profile.test == false and message.target.kind[1] == "bin" and
                   path.normalize(message.executable) == path.normalize(image) and
                   path.normalize(message.manifest_path) == path.normalize(manifest) and
                   path.normalize(message.target.src_path) == path.normalize(path.join(dir,"native/src/main.rs")),
                   "wrong evidence reader artifact")
            found = true
        end
    end
    assert(found and finished and not os.islink(image) and os.isfile(image) and
           hash.sha256(env.rustc) == compiler and hash.sha256(env.linker) == linker, "incomplete native build")
    local sha = assert(hash.sha256(image))
    data.write(path.join(output,"reader.json"),{triple=triple,compiler=compiler,linker=linker,image=sha,version=env.version})
    return {image=image,sha=sha,envs=env.envs}
end

function check(ctx,row,spec,work)
    local dir = path.join(ctx.root,"tools/pipeline/domains/gameplay/session")
    local opt = {rootdir=dir,anonymous=true}
    if modules[ctx.name] then return import(modules[ctx.name],opt).check(ctx,row,spec,work) end
    local core = path.join(ctx.root,"tools/pipeline/core")
    local data = import("data",{rootdir=core,anonymous=true})
    if ctx.name == "gameplay-rejoin" then
        if spec.mode == "reader-contract" then
            assert(spec.expect == "pass" and import("review_controls",opt).check(spec.check))
            data.write(path.join(work,"observed.json"),{suite=ctx.name,id=row.id,observed="pass",
                layer="offline-replay",reader="lua-rejoin-contract"})
            if row.id == ctx.cases[#ctx.cases].id then replay[ctx] = nil end
            return true
        end
        local reader = import("receipts",opt)
        local failure = reader.prepare(spec,dir,work,data)
        if failure then
            assert(spec.mode == "receipt" and failure == spec.expect and failure ~= "pass", failure)
            data.write(path.join(work,"observed.json"),{suite=ctx.name,id=row.id,observed=failure,
                layer="offline-replay",reader="lua-receipt"})
            if row.id == ctx.cases[#ctx.cases].id then replay[ctx] = nil end
            return true
        end
    else
        assert(ctx.name == "gameplay-replacement")
    end
    local state = replay[ctx] or build_reader(ctx,dir,core,data)
    replay[ctx] = state
    assert(not ctx.cancelled() and hash.sha256(state.image) == state.sha,"reader changed or cancelled")
    local build = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true})
    local out,err = build.guarded(ctx.host, function()
        local stdout,stderr = os.iorunv(state.image,{ctx.name,row.id,path.join(ctx.suite_dir,row.file),dir,work},
                                       {curdir=work,envs=state.envs})
        return stdout,stderr
    end)
    assert((out or "") == "" and (err or "") == "" and hash.sha256(state.image) == state.sha, "unexpected native output")
    local observed = data.read(path.join(work,"observed.json"))
    assert(observed.layer == "offline-replay" and observed.reader == "rust-replay" and observed.id == row.id and
        observed.suite == ctx.name and observed.observed == spec.expect, "unmatched native replay evidence")
    if row.id == ctx.cases[#ctx.cases].id then replay[ctx] = nil end
    return true
end
