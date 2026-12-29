local replay = {}
local modules = {["gameplay-movement"]="movement",["gameplay-trace"]="trace",["gameplay-variants"]="variants"}

local function build_reader(ctx,dir,core,data)
    assert(not os.getenv("WRECKSHOP_FIXTURE_TASK") and not os.getenv("WRECKSHOP_FIXTURE_RUN"),
        "native reader does not accept a legacy fixture slot")
    if ctx.slot then
        assert(ctx.name == "gameplay-rejoin", "wrong isolated replay producer")
        local fixtures = import("tools.pipeline.domains.launch.fixtures", {rootdir=ctx.root, anonymous=true})
        fixtures.isolated_producer_root(ctx)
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
    local manifest = path.join(dir,"native/Cargo.toml")
    assert(not os.exists(output) and not os.islink(output), "reused reader output")
    local compiler,linker = hash.sha256(env.rustc),hash.sha256(env.linker)
    assert(compiler and linker and not ctx.cancelled(), "missing tools or cancelled build")
    local args = {"build","--offline","--locked","--manifest-path",manifest,"--target",triple,
                  "--target-dir",output,"--bin","ws-gameplay-evidence","--message-format=json","--color","never"}
    local stdout,stderr = build.cargo(tool,args,{curdir=ctx.root})
    assert(type(stdout) == "string" and type(stderr) == "string", "incomplete Cargo streams")
    io.writefile(path.join(output,"cargo.jsonl"),stdout,{encoding="binary"})
    io.writefile(path.join(output,"cargo.stderr"),stderr,{encoding="binary"})
    local image = path.join(output,triple,"debug","ws-gameplay-evidence" .. host.exe_suffix)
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
    local out,err = os.iorunv(state.image,{ctx.name,row.id,path.join(ctx.suite_dir,row.file),dir,work},
                             {curdir=work,envs=state.envs})
    assert((out or "") == "" and (err or "") == "" and hash.sha256(state.image) == state.sha, "unexpected native output")
    local observed = data.read(path.join(work,"observed.json"))
    assert(observed.layer == "offline-replay" and observed.reader == "rust-replay" and observed.id == row.id and
        observed.suite == ctx.name and observed.observed == spec.expect, "unmatched native replay evidence")
    if row.id == ctx.cases[#ctx.cases].id then replay[ctx] = nil end
    return true
end
