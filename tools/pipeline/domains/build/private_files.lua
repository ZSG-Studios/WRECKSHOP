-- Packaging only. The private operation protocol belongs to Daybreak.
local name = "wreckshop-private-files"
local project = "tools/pipeline/domains/daybreak/native"
local consumer = "game/shared/networking/connection/private_process.rs"

local function primary(ctx,e)
    assert(not ctx.slot and not e.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "selected validation jobs have no private-files build grant")
    assert(not ctx.cancelled or not ctx.cancelled(),"cancelled before helper handoff")
end

function fingerprint(ctx,e)
    local map = e.files.snapshot(ctx.root,{project,consumer,"game/shared/networking/connection/private_windows.rs",
        "game/shared/networking/connection/private_unix.rs",".cargo","tools/pipeline/domains/build/private_files.lua",
        "tools/pipeline/domains/build/cargo.lua","tools/pipeline/backends/"..e.host.."/build.lua"})
    assert(map[project.."/Cargo.toml"] and map[project.."/Cargo.lock"] and map[project.."/src/main.rs"],
           "missing locked private-files project")
    return e.files.fingerprint(map)
end

function identity(ctx,e,file)
    local folder = path.join(ctx.root,project)
    assert(path.filename(file) == name..e.exe_suffix and os.isfile(file) and os.filesize(file)>0,"missing private-files sibling")
    return {file=path.filename(file),target=e.target_triple,sha256=e.files.file_hash(file),
        inputsSha256=fingerprint(ctx,e),manifestSha256=e.files.file_hash(path.join(folder,"Cargo.toml")),
        lockSha256=e.files.file_hash(path.join(folder,"Cargo.lock")),
        compilerSha256=e.files.file_hash(e.rustc),linkerSha256=e.files.file_hash(e.linker)}
end

function verify(ctx,e,file,expected)
    primary(ctx,e)
    local observed = identity(ctx,e,file)
    for key,value in pairs(observed) do
        assert(expected and expected[key] == value,"private-files receipt mismatch for " .. key)
    end
    return observed
end

-- The selected owner supplies its private log directory and validates the
-- exact invocation. It never executes an image from the primary build tree.
local function compile(ctx,e,selected)
    if not selected then primary(ctx,e) end
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local cargo = import("tools.pipeline.domains.build.cargo",{rootdir=ctx.root,anonymous=true})
    local folder = path.join(ctx.root,project)
    local target = path.join(e.data,"build/pipeline/private-files",e.host,e.host_arch)
    local image = path.join(target,e.target_triple,"debug",name..e.exe_suffix)
    local work = selected and selected.logs or e.files.unique(e.temp)
    return e.files.exclusive(path.join(e.data,"locks/private-files.lock"),function()
        local before = fingerprint(ctx,e)
        local argv = {"build","--offline","--locked","--frozen","--manifest-path",path.join(folder,"Cargo.toml"),
            "--target",e.target_triple,"--target-dir",target,"--bin",name,"--message-format=json-render-diagnostics"}
        if selected then selected.begin_compile(argv) end
        local text = cargo.invoke(ctx,e,argv,{curdir=ctx.root,stdout=path.join(work,"cargo.jsonl"),stderr=path.join(work,"cargo.stderr")})
        local found,finished = false,false
        for line in text:gmatch("[^\r\n]+") do
            local row = data.decode(line,"private-files Cargo output")
            assert(not finished,"unexpected data after private-files build")
            if row.reason == "compiler-artifact" and type(row.executable) == "string" then
                assert(not found and row.target.name == name and row.profile.test == false and
                    table.concat(row.target.kind,",") == "bin" and path.absolute(row.executable) == image and
                    path.absolute(row.target.src_path) == path.join(folder,"src/main.rs"),
                    "unexpected private-files executable")
                found = true
            elseif row.reason == "build-finished" then
                assert(found and row.success == true,"private-files build was incomplete")
                finished = true
            end
        end
        assert(finished,"missing private-files build result")
        local receipt = identity(ctx,e,image)
        assert(receipt.inputsSha256 == before,"private-files inputs changed during compilation")
        if selected then
            selected.end_compile(receipt)
            return {source=image,receipt=receipt}
        end
        local copy = path.join(work,receipt.file)
        e.files.publish(image,copy,receipt.sha256)
        verify(ctx,e,copy,receipt)
        e.files.write_record(path.join(work,"artifact.json"),receipt)
        return {source=copy,receipt=receipt}
    end)
end

function prepare(ctx,e)
    return compile(ctx,e,nil)
end

function selected_build(ctx,e)
    assert(ctx.slot and ctx.command == "build" and e.slot == ctx.slot and e.private_slot,
           "selected packaging requires an admitted build step")
    return compile(ctx,e,e.private_slot)
end

function product(prepared,folder)
    local receipt = prepared.receipt
    return {source=prepared.source,destination=path.join(folder,receipt.file),sha256=receipt.sha256}
end

-- Only native game test harnesses use this operation. A registry-only query,
-- SDK test, helper test or package build never gains the runtime environment.
function harness(ctx,e,argv,output)
    if argv[1] ~= "test" then return end
    local game,target,profile = false,nil,"dev"
    for i,arg in ipairs(argv) do
        if arg == "--" then break end
        if arg == "--workspace" or ((arg == "-p" or arg == "--package") and argv[i+1] == "wreckshop") then game = true end
        if arg == "--target" then target = argv[i+1] end
        if arg == "--profile" then profile = argv[i+1] end
        if arg == "--release" then profile = "release" end
    end
    if not game then return end
    assert(not target or target == e.target_triple,"non-native private-files test requested")
    assert(profile == "dev" or profile == "test","unsupported private-files test profile")
    if e.slot then
        assert(e.private_slot,"missing workspace test binding")
        return e.private_slot.harness(argv,output)
    end
    primary(ctx,e)
    return path.join(target and path.join(output,target) or output,"debug/deps")
end

function with_harness(ctx,e,dir,options,action)
    if e.slot then
        assert(e.private_slot,"missing selected harness binding")
        return e.private_slot.execute(dir,options,action)
    end
    primary(ctx,e)
    local root = path.join(ctx.root,".data")
    local function owned(location)
        local rel = path.relative(location,root):gsub("\\","/")
        assert(path.is_absolute(location) and not path.is_absolute(rel) and not rel:find("..",1,true)
            and not rel:match("^tmp/validation%-"),"unexpected private-files test output")
        return rel
    end
    assert(owned(dir):match("/debug/deps$"),"expected Cargo test directory")
    if options.stdout then owned(options.stdout) end
    local prepared = prepare(ctx,e)
    local item = product(prepared,dir)
    local claim = path.join(e.data,"locks","private-files-test-"..e.files.digest(dir)..".lock")
    local result = e.files.exclusive(claim,function()
        e.files.publish_set({item},e.temp)
        local receipt = verify(ctx,e,item.destination,prepared.receipt)
        local isolated = table.copy(options)
        isolated.envs = table.copy(options.envs or {})
        isolated.envs.WRECKSHOP_PRIVATE_HELPER_SHA256 = receipt.sha256
        if options.stdout then
            local record = path.join(path.directory(options.stdout),"private-files.json")
            assert(not os.exists(record) and not os.islink(record),"existing private-files evidence")
            e.files.write_record(record,receipt)
        end
        local out,err = action(isolated)
        e.private_test = verify(ctx,e,item.destination,receipt)
        return {out,err}
    end)
    return result[1],result[2]
end

-- Both role binaries and the default server worker are Cargo products of
-- this checkout. Reuse the existing index, working tree and added-file
-- engine identity so a handoff does not copy or scan every engine asset.
function role_inputs(ctx,e)
    primary(ctx,e)
    local common = import("tools.pipeline.domains.backlog.common",{rootdir=ctx.root,anonymous=true})
    local current = {root=ctx.root,backlog_env=e,cancelled=ctx.cancelled or function() return false end}
    local sources = e.files.snapshot(ctx.root,{"Cargo.toml","Cargo.lock",".cargo","game",
        "tools/addons/dotnet/pack/Cargo.toml","tools/pipeline/domains/build/roles.lua",
        "tools/pipeline/domains/build/cargo.lua","tools/pipeline/domains/build/private_files.lua",
        "tools/pipeline/backends/"..e.host})
    sources.engine = common.engine(current)
    return e.files.fingerprint(sources)
end

-- Launch can check the published pair again before each start. A live provider
-- must additionally compare the returned digest with its independently reviewed pin.
function role(ctx,e,program,expected)
    primary(ctx,e)
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local proof = program..".build.json"
    local hash = e.files.file_hash(proof)
    local row = data.read(proof)
    local role = row.role
    assert(role == "client" or role == "server" or role == "incompatible-client","wrong private-files consumer")
    local client = role == "incompatible-client"
    local root = path.join(e.output,"live")
    if row.trial then root = path.join(root,"gameplay-trial") end
    local folder = path.join(root,client and "client" or role)
    local file = path.join(folder,(client and "wreckshop-client-incompatible" or "wreckshop")..e.exe_suffix)
    local features = client and "test-incompatible-client" or role == "server" and "server" or nil
    if row.trial then features = (features or "client")..",gameplay-trial" end
    assert(type(row.trial) == "boolean" and file == program and row.target == e.target_triple and
        row.features == (features or "default") and row.program == e.files.file_hash(program),"wrong role image or target")
    assert(row.inputsSha256 == role_inputs(ctx,e),"role or worker sources changed since packaging")
    if role == "server" then
        assert(row.worker == e.files.file_hash(path.join(folder,"wreckshop-worker"..e.exe_suffix)),
               "server worker and role receipt disagree")
    end
    local sibling = path.join(folder,name..e.exe_suffix)
    local pin = verify(ctx,e,sibling,row.privateHelper)
    assert(e.files.file_hash(proof) == hash and (not expected or expected == pin.sha256),"private-files pin changed")
    return {path=sibling,sha256=pin.sha256,receiptSha256=hash,worker=row.worker,
            envs={WRECKSHOP_PRIVATE_HELPER_SHA256=pin.sha256}}
end
