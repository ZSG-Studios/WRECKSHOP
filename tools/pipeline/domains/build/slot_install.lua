-- The owner inspects only the selected offline cache. Repeat after acquiring
-- the native lease. Neither the bootstrap installation nor its Cargo home
-- can act as the selected toolchain.
local function folder(base,relative)
    for part in relative:gmatch("[^/]+") do
        base = path.join(base,part)
        assert(not os.islink(base) and (not os.exists(base) or os.isdir(base)),"invalid selected installation directory")
    end
    return base
end

local function bound(files,base)
    local record = path.join(folder(base,"tools/rust"),".record")
    return files.fingerprint({rust=files.file_hash(record)})
end

local function step_name(value)
    assert(type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$"),"invalid installation step")
    return value
end

function preflight(ctx,command,tools)
    local opts = {rootdir=ctx.root,anonymous=true}
    local files = import("tools.pipeline.domains.build.files",opts)
    local data = import("tools.pipeline.core.data",opts)
    local ledger = path.join(ctx.root,".data/tmp/validation-lifecycle")
    local scopePath = path.join(ledger,tools.slot..".scope.json")
    local scope = data.read(scopePath)
    local function inside(file,root)
        return file == root or file:sub(1,#root+1) == root.."/"
    end
    local function key(name)
        return tools.host == "linux" and name or name:lower()
    end
    for _,dir in ipairs({"build/xmake","cache/xmake","cache/xdg","cache/cargo","tools/rust","tools/staging"}) do
        local owned = false
        for _,root in ipairs(scope.roots) do
            if inside(dir,key(root)) then owned = true end
            assert(not (key(root) ~= dir and inside(key(root),dir)),"overlapping selected tool directory")
        end
        assert(owned,"unowned selected tool directory "..dir)
        for _,keep in ipairs(scope.retain) do
            assert(not inside(dir,key(keep)) and not inside(key(keep),dir),"retained selected tool directory")
        end
    end
    if not command then return end
    assert(command == "setup" or command == "doctor","unexpected toolchain consumer")
    local base = path.join(ctx.root,".data/tmp/validation-"..tools.slot)
    local rust = folder(base,"tools/rust")
    folder(base,"tools/staging")
    local prior = folder(base,"validation/toolchain/setup")
    local pins = path.join(ctx.root,"tools/pipeline/backends",tools.host,"toolchain.json")
    local pin = data.read(pins)
    assert(files.file_hash(pins) == tools.toolchainSha256,"changed selected component table")
    if not os.isdir(rust) then
        assert(command == "setup" and not os.exists(prior),"missing selected installation")
        -- This negative control must fail under the active child, preserving
        -- its log, exit and terminal teardown. No parent network fallback.
        if tools.phase == "missing-archive" and not ctx.slot then return end
        local installation = import("tools.pipeline.domains.build.installation",opts)
        installation.staged_components({files=files,pins=pin,target_triple=pin.Target,
            downloads=folder(base,"cache/downloads")})
        assert(tools.phase ~= "missing-archive","invalid negative control: every required archive is present")
        return
    end
    assert(tools.phase ~= "missing-archive","negative control must not reuse installed tools")
    assert(os.isdir(prior),"no previous selected setup")
    if not pin.Archives then
        local manifest = path.join(folder(base,"cache/downloads"),path.filename(pin.RustManifest))
        assert(files.file_hash(manifest) == pin.RustManifestSha256:upper(),"changed Rust channel manifest")
    end
    local fingerprint = bound(files,base)
    local count = 0
    for _,dir in ipairs(os.dirs(path.join(prior,"*"),{hidden=true})) do
        local step = step_name(path.filename(dir))
        local file = path.join(folder(prior,step),"result.json")
        local digest = files.file_hash(file)
        local row = data.read(file)
        local nonce = row.log:match("^"..tools.slot:gsub("%-","%%-").."%-step%-([a-f0-9]+)%.log$")
        assert(nonce and #nonce == 32,"invalid selected setup log")
        local log = path.join(ledger,row.log)
        local request = data.read(log..".request.json")
        local seal = data.read(log..".finished.json")
        assert(files.file_hash(log..".request.json") == step and request.log == row.log and request.slot == tools.slot
            and request.task == "ws-slot" and request.action == "consume" and request.job == tools.job and request.data == base
            and request.offline == true and request.argv[#request.argv] == "setup" and request.scopeSha == files.file_hash(scopePath)
            and request.programSha == tools.xmake.sha256 and data.read(log..".started.json").step == step
            and seal.step == step and seal.installSha == digest and row.step == step and row.schema == 1
            and row.result == "pass" and row.exitCode == 0 and row.command == "setup" and row.slot == tools.slot
            and row.job == tools.job and row.scopeSha == request.scopeSha and row.fingerprint == fingerprint
            and row.toolchainSha256 == tools.toolchainSha256 and row.ownerRootSha256 == tools.ownerRootSha256
            and files.file_hash(file) == digest,"unsealed or changed selected installation")
        count = count + 1
    end
    assert(count > 0,"selected Unix toolchain requires an authenticated setup")
end

function record(ctx,e,request,step,result)
    local tools = e.slot_bootstrap.tools
    assert(not ctx.cancelled() and (ctx.command == "setup" or ctx.command == "doctor") and
        result.result == "pass" and result.exitCode == 0 and result.fingerprint == bound(e.files,e.data),
        "incomplete selected installation")
    local parent = folder(e.data,"validation/toolchain/"..ctx.command)
    local dir = path.join(parent,step_name(step))
    assert(not os.exists(dir) and not os.islink(dir),"reused selected installation receipt")
    local file = path.join(dir,"result.json")
    e.files.write_record(file,{schema=1,command=ctx.command,result="pass",exitCode=0,slot=ctx.slot,job=ctx.job,
        phase=ctx.phase,ownerRootSha256=tools.ownerRootSha256,toolchainSha256=tools.toolchainSha256,host=ctx.host,
        arch=ctx.host_arch,log=request.log,step=step,scopeSha=request.scopeSha,fingerprint=result.fingerprint})
    return e.files.file_hash(file)
end
