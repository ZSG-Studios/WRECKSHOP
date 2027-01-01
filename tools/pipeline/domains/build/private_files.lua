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
local function compile(ctx,e,selected,compact_work)
    if not selected then primary(ctx,e) end
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local cargo = import("tools.pipeline.domains.build.cargo",{rootdir=ctx.root,anonymous=true})
    local folder = path.join(ctx.root,project)
    local target = compact_work and path.join(compact_work,"helper") or
        path.join(e.data,"build/pipeline/private-files",e.host,e.host_arch)
    local image = path.join(target,e.target_triple,"debug",name..e.exe_suffix)
    local work = selected and selected.logs or e.files.unique(compact_work or e.temp)
    return e.files.exclusive(path.join(e.data,"locks/private-files.lock"),function()
        if compact_work then
            assert(not os.exists(target) and not os.islink(target),"Compact helper Cargo target already exists")
        end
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
        return {source=copy,receipt=receipt,cargoImage=compact_work and image or nil}
    end)
end

function prepare(ctx,e)
    return compile(ctx,e,nil)
end

function prepare_compact(ctx,e,generation)
    assert(ctx.command == "build-compact-dev" and ctx.offline == true and not e.compact_role_publication_sha256,
        "Compact helper requires the registered offline build")
    local compact = import("tools.pipeline.domains.build.compact",{rootdir=ctx.root,anonymous=true})
    return compile(ctx,e,nil,compact.generation_root(ctx,e,generation))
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
local function harness_owned(ctx,location)
    local root = path.join(ctx.root,".data")
    local rel = path.relative(location,root):gsub("\\","/")
    assert(path.is_absolute(location) and not path.is_absolute(rel) and not rel:find("..",1,true)
        and not rel:match("^tmp/validation%-"),"unexpected private-files test output")
    return rel
end
local function harness_ancestors(ctx,file)
    local current = path.directory(file)
    while true do
        assert(os.isdir(current) and not os.islink(current),"linked or missing Cargo test ancestry")
        if current == ctx.root then break end
        local parent = path.directory(current)
        assert(parent and parent ~= current and #parent < #current,"invalid Cargo test ancestry")
        current = parent
    end
end
local harness_bindings = {}
function harness(ctx,e,argv,output,executable)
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
        assert(executable == nil,"selected harness layout requires its original slot contract")
        return e.private_slot.harness(argv,output)
    end
    primary(ctx,e)
    local debug = path.join(target and path.join(output,target) or output,"debug")
    if executable == nil then return path.join(debug,"deps") end
    assert(path.is_absolute(executable) and path.normalize(executable) == executable and
        os.isfile(executable) and not os.islink(executable) and os.filesize(executable)>0,
        "missing original Cargo-selected test executable")
    harness_owned(ctx,executable)
    harness_ancestors(ctx,executable)
    local directory = path.directory(executable)
    local leaf = path.filename(executable)
    local unit = leaf:match("^wreckshop%-([0-9a-f]+)" .. (e.exe_suffix == ".exe" and "%.exe" or "") .. "$")
    assert(unit and #unit == 16,"unexpected Cargo test image name")
    local deps = path.join(debug,"deps")
    local nested = path.join(debug,"build","wreckshop",unit,"out")
    assert(directory == deps or e.host == "windows" and directory == nested,
        "unexpected Cargo-selected harness location")
    local binding = {}
    harness_bindings[binding] = {ctx=ctx,env=e,dir=directory,image=executable,
        sha256=e.files.file_hash(executable),debug=debug,unit=unit}
    return directory,binding
end

function with_harness(ctx,e,dir,options,action,binding)
    if e.slot then
        assert(binding == nil,"selected harness does not accept a primary image handoff")
        assert(e.private_slot,"missing selected harness binding")
        return e.private_slot.execute(dir,options,action)
    end
    primary(ctx,e)
    local function owned(location) return harness_owned(ctx,location) end
    local original = binding and harness_bindings[binding] or nil
    if binding then
        assert(original and original.ctx == ctx and original.env == e and original.dir == dir,
            "missing, reused or unrelated original Cargo image binding")
        harness_bindings[binding] = nil
        owned(dir);owned(original.image);harness_ancestors(ctx,original.image)
        assert(path.directory(original.image) == dir and os.isfile(original.image) and not os.islink(original.image) and
            e.files.file_hash(original.image) == original.sha256,"Cargo-selected test image changed before helper placement")
    else
        assert(owned(dir):match("/debug/deps$"),"expected original Cargo test image handoff")
    end
    if options.stdout then owned(options.stdout) end
    local prepared = prepare(ctx,e)
    local item = product(prepared,dir)
    local claim = path.join(e.data,"locks","private-files-test-"..e.files.digest(dir)..".lock")
    local result = e.files.exclusive(claim,function()
        e.files.publish_set({item},e.temp)
        local receipt = verify(ctx,e,item.destination,prepared.receipt)
        if original then
            harness_ancestors(ctx,original.image)
            assert(os.isfile(original.image) and not os.islink(original.image) and
                e.files.file_hash(original.image) == original.sha256,"Cargo-selected test image changed before execution")
        end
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
        if original then
            harness_ancestors(ctx,original.image)
            assert(os.isfile(original.image) and not os.islink(original.image) and
                e.files.file_hash(original.image) == original.sha256,"Cargo-selected test image changed during execution")
        end
        return {out,err}
    end)
    return result[1],result[2]
end

-- Trial callers already retained and checked the exact Cargo compiler artifact.
-- They pass the native target root (without a target triple subdirectory).
function with_trial_harness(ctx,e,target,executable,options,action)
    primary(ctx,e)
    local dir,binding = harness(ctx,e,{"test","-p","wreckshop"},target,executable)
    assert(dir and binding,"missing original native trial harness binding")
    return with_harness(ctx,e,dir,options,action,binding)
end

local steady_initial_protocol = "tools/pipeline/domains/launch/native/src/steady_initial_protocol.rs"

-- Use the package definitions embedded by game/runtime/addon-host/sources.rs.
-- Direct file paths avoid pinning unrelated addon sources or generated data.
local function role_sources(e)
    local sources = {"Cargo.toml","Cargo.lock",".cargo","game",
        "tools/addons/dotnet/pack/Cargo.toml","tools/pipeline/domains/build/roles.lua",
        "tools/pipeline/domains/build/cargo.lua","tools/pipeline/domains/build/private_files.lua",
        "tools/pipeline/backends/"..e.host,
        "experiences/movement/experience.toml","experiences/movement/shared/profile.toml",
        "experiences/movement/client/profile.toml","experiences/movement/server/profile.toml"}
    for _, language in ipairs({"rust","c","cpp","zig","odin","c3","assemblyscript","csharp","luau"}) do
        local package = "addons/" .. language .. "/movement/"
        table.join2(sources,{package .. "addon.toml",package .. "client/profile.toml",package .. "server/profile.toml"})
    end
    return sources
end

-- A supervised role start may reuse one complete role verification while
-- `wreckshop-launch hold` keeps every input it read unchanged. Without a holder
-- nothing is retained and every check is complete. A holder that is lost or
-- reports a change refuses; it never downgrades to reuse.
--
-- Why no holder can protect a start, or nil. A compact publication is read
-- outside the held set.
function holder_unavailable(e)
    if not e.image then return "no prepared supervisor image" end
    if e.compact_role_publication_sha256 then return "compact publication is outside the held set" end
end

-- Every input is opened before the first hash reads it. A held file cannot be
-- written, replaced, renamed or have a parent folder renamed, so each hash by
-- path reads the held file.
--
-- A second role request under the same hold (the planned replacement) also
-- repeats the engine identity and the source file list once.
function begin_role_start(ctx,e,open)
    if e.role_start then
        e.role_start.compare = true
        return
    end
    if not open then
        local reason = holder_unavailable(e)
        if reason then
            if type(ctx.launch_record) == "table" then
                ctx.launch_record.roleInputHold = {status="unavailable",reason=reason}
            end
            return
        end
        assert(hash.sha256(e.image) == e.identity,"role input holder image changed")
        open = function()
            return import("holder",{rootdir=path.join(ctx.root,"tools/pipeline/domains/launch/native"),
                anonymous=true}).open(ctx,e.image)
        end
    end
    e.role_start = {holder=open(),roles={},seen={},folders={}}
end

function end_role_start(e)
    local start = e.role_start
    e.role_start = nil
    if start then start.holder.close() end
end

-- A failed, late or missing answer is final: no later answer restores reuse.
local function held(start)
    if not start.lost and start.holder.check() == true then return end
    start.lost = true
    assert(false,"held role inputs changed or holder lost")
end

-- A holder lost after the last comparison still refuses the start.
function confirm_role_start(e)
    if e.role_start then held(e.role_start) end
end

local function engine_identity(ctx,e)
    local common = import("tools.pipeline.domains.backlog.common",{rootdir=ctx.root,anonymous=true})
    return common.engine({root=ctx.root,backlog_env=e,cancelled=ctx.cancelled or function() return false end})
end

-- The watches already report changes. This asks Git and the folders again, so
-- the result does not rest on change notifications alone.
local function compare(ctx,e,start)
    local same = engine_identity(ctx,e) == start.engine
    for folder,count in pairs(start.folders) do
        local files = e.files.entries(folder)
        same = same and #files == count
        for _,file in ipairs(files) do same = same and start.seen[path.join(folder,file)] == true end
    end
    if not same then
        start.lost = true
        assert(false,"held role sources or engine differ")
    end
    start.compare = nil
end

local function hold_once(start,kind,target)
    if not start.seen[target] then
        start.holder.hold(kind,target)
        start.seen[target] = true
    end
end
local function hold_file(start,file) hold_once(start,"file",file) end
local function hold_tree(start,folder) hold_once(start,"tree",folder) end

-- Acquire before the verification reads. A folder's watch is only queued when
-- it is listed here. The check before verification waits for the watch, and the
-- source snapshot lists the folder again, so an added file is still seen.
local function hold_inputs(ctx,e,start,program)
    if not start.common then
        local names = role_sources(e)
        table.join2(names,{project,consumer,"game/shared/networking/connection/private_windows.rs",
            "game/shared/networking/connection/private_unix.rs"})
        hold_tree(start,path.join(ctx.root,"engine"))
        for _,name in ipairs(names) do
            local location = path.join(ctx.root,name)
            if os.isdir(location) then
                hold_tree(start,location)
                local files = e.files.entries(location)
                for _,file in ipairs(files) do hold_file(start,path.join(location,file)) end
                start.folders[location] = #files
            else
                hold_file(start,location)
            end
        end
        -- The engine identity also depends on the index and the ignore rules.
        hold_file(start,path.join(ctx.root,".git","index"))
        for _,name in ipairs({".git/config",".git/info/exclude",".gitignore",".gitattributes"}) do
            local file = path.join(ctx.root,name)
            if os.isfile(file) then hold_file(start,file) else start.holder.hold("absent",file) end
        end
        hold_file(start,path.absolute(e.rustc,ctx.root))
        hold_file(start,path.absolute(e.linker,ctx.root))
        start.common = true
    end
    local folder = path.directory(program)
    hold_file(start,program..".build.json")
    hold_file(start,program)
    hold_file(start,path.join(folder,name..e.exe_suffix))
    local worker = path.join(folder,"wreckshop-worker"..e.exe_suffix)
    if os.isfile(worker) then hold_file(start,worker) end
end

local function handoff(result)
    local envs = {}
    for key,value in pairs(result.envs) do envs[key] = value end
    return {path=result.path,sha256=result.sha256,receiptSha256=result.receiptSha256,worker=result.worker,envs=envs}
end

-- The digest of a program this start verified and still holds, or nil.
function held_program(e,program)
    local start = e.role_start
    local kept = start and start.roles[program]
    if not kept then return nil end
    held(start)
    return kept.program
end

-- The same answer, with the time this start had verified the image under it.
function held_image(e,program)
    local digest = held_program(e,program)
    if not digest then return nil end
    return {sha256=digest:upper(),sinceMs=e.role_start.roles[program].sinceMs}
end

-- Both role binaries and the default server worker are Cargo products of
-- this checkout. Reuse the existing index, working tree and added-file
-- engine identity so a handoff does not copy or scan every engine asset.
function role_inputs(ctx,e,stock_client)
    primary(ctx,e)
    if stock_client == nil then
        stock_client = ctx.command == "build-client" or ctx.command == "build-compact-dev"
    end
    local names = role_sources(e)
    if e.target == "windows" and stock_client then
        table.insert(names,steady_initial_protocol)
    end
    local sources = e.files.snapshot(ctx.root,names)
    -- Three Git processes. Reused only under a holder that watches the engine.
    local start = e.role_start
    if start and not start.common then start = nil end
    sources.engine = start and start.engine or engine_identity(ctx,e)
    if start then start.engine = sources.engine end
    return e.files.fingerprint(sources)
end

-- Launch can check the published pair again before each start. A live provider
-- must additionally compare the returned digest with its independently reviewed pin.
function role(ctx,e,program,expected)
    primary(ctx,e)
    local start = e.role_start
    if start then
        if start.compare then compare(ctx,e,start) end
        local kept = start.roles[program]
        if kept then
            held(start)
            assert(not expected or expected == kept.result.sha256,"private-files pin changed")
            return handoff(kept.result)
        end
        hold_inputs(ctx,e,start,program)
        held(start)
    end
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local proof = program..".build.json"
    local compact, publication, images
    if e.compact_role_publication_sha256 ~= nil then
        compact = import("tools.pipeline.domains.build.compact",{rootdir=ctx.root,anonymous=true})
        publication,images = compact.read(ctx,e,e.compact_role_publication_sha256)
        assert(program == images.client or program == images.server,"Unexpected compact role path")
    end
    local hash = e.files.file_hash(proof)
    local row = compact and compact.read_pinned(ctx,e,proof,hash) or data.read(proof)
    local role = row.role
    assert(role == "client" or role == "server" or role == "incompatible-client","wrong private-files consumer")
    local client = role == "incompatible-client"
    local root = path.join(e.output,"live")
    if compact then
        local entry = publication.roles[role]
        assert(entry and (role == "client" or role == "server") and row.trial == false and
            row.policy == "compact-dev" and row.inputsSha256 == publication.inputsSha256 and
            entry.receiptSha256 == hash and entry.programSha256 == row.program and entry.workerSha256 == row.worker,
            "Compact role receipt differs from the reviewed publication")
        root = compact.root(ctx,e)
    else
        assert(row.policy == nil,"Role publication policy requires explicit selection")
    end
    if row.trial then root = path.join(root,"gameplay-trial") end
    local folder = path.join(root,client and "client" or role)
    local file = path.join(folder,(client and "wreckshop-client-incompatible" or "wreckshop")..e.exe_suffix)
    local features = client and "test-incompatible-client" or role == "server" and "server" or nil
    if row.trial then features = (features or "client")..",gameplay-trial" end
    assert(type(row.trial) == "boolean" and file == program and row.target == e.target_triple and
        row.features == (features or "default") and row.program == e.files.file_hash(program),"wrong role image or target")
    -- The compact manifest binds its pair together. Ordinary receipts
    -- select the external Windows debug input only for the stock client.
    local stock_client = compact ~= nil or (role == "client" and not row.trial)
    if start and e.target == "windows" and stock_client then
        hold_file(start,path.join(ctx.root,steady_initial_protocol))
        held(start)
    end
    assert(row.inputsSha256 == role_inputs(ctx,e,stock_client),"role or worker sources changed since packaging")
    if role == "server" then
        assert(row.worker == e.files.file_hash(path.join(folder,"wreckshop-worker"..e.exe_suffix)),
               "server worker and role receipt disagree")
    end
    local sibling = path.join(folder,name..e.exe_suffix)
    local pin = verify(ctx,e,sibling,row.privateHelper)
    if compact then
        assert(publication.roles[role].helperSha256 == pin.sha256 and
            publication.toolchain.compilerSha256 == pin.compilerSha256 and
            publication.toolchain.linkerSha256 == pin.linkerSha256,"Compact helper or toolchain differs from the reviewed publication")
        compact.recheck(ctx,e,e.compact_role_publication_sha256)
    end
    assert(e.files.file_hash(proof) == hash and (not expected or expected == pin.sha256),"private-files pin changed")
    local result = {path=sibling,sha256=pin.sha256,receiptSha256=hash,worker=row.worker,
                    envs={WRECKSHOP_PRIVATE_HELPER_SHA256=pin.sha256}}
    if start then
        -- Nothing may have changed while the verification was reading.
        held(start)
        start.roles[program] = {result=handoff(result),program=row.program,sinceMs=os.mclock()}
    end
    return result
end
