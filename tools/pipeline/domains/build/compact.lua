-- The compact Windows publication is a separate set of ordinary role binaries.
local policy = "compact-dev"
local target = "x86_64-pc-windows-gnullvm"
local definition = "tools/pipeline/domains/build/compact.lua"
local roles_order = {"server","client"}
local link_order = {"worker","server","client"}

local function digest(value)
    return type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$") ~= nil
end

local function module(ctx,name)
    return import("tools.pipeline." .. name,{rootdir=ctx.root,anonymous=true})
end

local function active(ctx)
    assert(not ctx.cancelled or not ctx.cancelled(),"Cancelled compact role publication")
end

function root(ctx,e)
    assert(ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64" and
        ctx.target_arch == "x86_64" and e.target_triple == target and e.exe_suffix == ".exe" and
        not ctx.slot and not ctx.data_root and not e.slot and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
        "Compact roles require primary Windows x86_64")
    local data = path.join(ctx.root,".data")
    local live = path.join(e.output,"live")
    local directory = path.join(live,policy)
    assert(path.is_absolute(ctx.root) and e.output == path.join(data,"build"),"Unexpected compact output root")
    for _,folder in ipairs({data,e.output,live,directory,path.join(directory,"server"),path.join(directory,"client")}) do
        assert(not os.islink(folder),"Linked compact role directory")
    end
    active(ctx)
    return directory
end

function generation_root(ctx,e,generation)
    assert(type(generation) == "string" and #generation == 32 and generation:match("^[0-9a-f]+$"),
        "Invalid compact build generation")
    local targets = path.join(root(ctx,e),"targets")
    local directory = path.join(targets,generation)
    assert(os.isdir(directory) and not os.islink(targets) and not os.islink(directory),
        "Missing ordinary compact build generation")
    return directory
end

local function images(directory)
    return {client=path.join(directory,"client","wreckshop.exe"),
        server=path.join(directory,"server","wreckshop.exe"),
        worker=path.join(directory,"server","wreckshop-worker.exe")}
end

local function link_spec(directory,generation,role)
    local package = role == "worker" and "wreckshop-worker" or "wreckshop"
    local output = path.join(directory,"targets",generation,role)
    local source = path.join(output,target,"debug",package .. ".exe")
    local argv = {"rustc","--locked","--offline","-p",package,"--bin",package,
        "--target",target,"--target-dir",output,"--profile","dev","--message-format=json-render-diagnostics"}
    if role == "server" then table.join2(argv,{"--no-default-features","--features","server"}) end
    table.join2(argv,{"--","-C","strip=debuginfo"})
    return package,source,argv
end

function read_pinned(ctx,e,file,sha)
    assert(digest(sha) and os.isfile(file) and not os.islink(file),"Missing ordinary pinned compact data")
    local raw = io.readfile(file,{encoding="binary"})
    assert(e.files.digest(raw) == sha,"Compact data differs from its pin")
    return module(ctx,"core.data").decode(raw,file)
end

function recheck(ctx,e,sha)
    assert(digest(sha) and e.files.file_hash(path.join(root(ctx,e),"publication.json")) == sha,
        "Compact publication changed during verification")
end

function read(ctx,e,sha)
    local directory = root(ctx,e)
    local record = read_pinned(ctx,e,path.join(directory,"publication.json"),sha)
    local data = module(ctx,"core.data")
    assert(data.is_object(record) and record.schema == 1 and record.policy == policy and record.target == target and
        digest(record.inputsSha256) and record.producerSha256 == e.files.file_hash(path.join(ctx.root,definition)) and
        type(record.generation) == "string" and #record.generation == 32 and record.generation:match("^[0-9a-f]+$") and
        data.is_object(record.toolchain) and digest(record.toolchain.cargoSha256) and
        digest(record.toolchain.compilerSha256) and digest(record.toolchain.linkerSha256) and
        data.is_object(record.roles) and data.is_object(record.links),"Invalid compact publication identity")
    for _,role in ipairs(roles_order) do
        local entry = record.roles[role]
        assert(data.is_object(entry) and digest(entry.programSha256) and digest(entry.receiptSha256) and
            digest(entry.helperSha256) and (role ~= "server" or digest(entry.workerSha256)),
            "Invalid compact role publication entry")
    end
    assert(record.roles.client.workerSha256 == nil and
        record.roles.client.helperSha256 == record.roles.server.helperSha256,"Inconsistent compact role set")
    for _,role in ipairs(link_order) do
        local link = record.links[role]
        local expected = role == "worker" and record.roles.server.workerSha256 or record.roles[role].programSha256
        local _,source,argv = link_spec(directory,record.generation,role)
        assert(data.is_object(link) and link.sha256 == expected and digest(link.stdoutSha256) and
            digest(link.stderrSha256) and link.executable == source and data.is_array(link.arguments) and
            #link.arguments == #argv,"Compact link evidence differs from its role set")
        for i,value in ipairs(argv) do assert(link.arguments[i] == value,"Unexpected compact Cargo argument") end
    end
    recheck(ctx,e,sha)
    return record,images(directory)
end

function roles(ctx,e,sha)
    assert(e.compact_role_publication_sha256 == nil or e.compact_role_publication_sha256 == sha,
        "Conflicting compact publication selections")
    local record,paths = read(ctx,e,sha)
    local selected = table.copy(e)
    selected.compact_role_publication_sha256 = sha
    local private = module(ctx,"domains.build.private_files")
    for _,role in ipairs(roles_order) do
        private.role(ctx,selected,paths[role],record.roles[role].helperSha256)
    end
    recheck(ctx,e,sha)
    return paths
end

local function link(ctx,e,directory,generation,work,role)
    local package,source,argv = link_spec(directory,generation,role)
    local source_main = path.join(ctx.root,role == "worker" and "game/runtime/addon-worker/src/main.rs" or "game/main.rs")
    local stdout,stderr = path.join(work,role .. "-cargo.jsonl"),path.join(work,role .. "-cargo.stderr")
    local text = module(ctx,"domains.build.cargo").invoke(ctx,e,argv,{stdout=stdout,stderr=stderr})
    local data = module(ctx,"core.data")
    local found,finished = false,false
    for line in text:gmatch("[^\r\n]+") do
        local row = data.decode(line,"Compact Cargo output")
        assert(not finished,"Unexpected data after compact Cargo result")
        if row.reason == "compiler-artifact" and type(row.executable) == "string" then
            assert(not found and row.target.name == package and table.concat(row.target.kind,",") == "bin" and
                row.profile.test == false and path.absolute(row.target.src_path) == source_main and
                path.absolute(row.executable) == source,"Unexpected compact Cargo executable")
            found = true
        elseif row.reason == "build-finished" then
            assert(found and row.success == true,"Compact Cargo result is incomplete")
            finished = true
        end
    end
    assert(finished and os.isfile(source) and os.filesize(source) > 0,"Missing compact Cargo result")
    return source,{sha256=e.files.file_hash(source),executable=source,arguments=argv,
        stdoutSha256=e.files.file_hash(stdout),stderrSha256=e.files.file_hash(stderr)}
end

function run(ctx,e)
    assert(ctx.command == "build-compact-dev" and ctx.offline == true and not ctx.subject and not e.compact_role_publication_sha256,
        "Expected the registered offline compact build")
    local directory = root(ctx,e)
    local paths = images(directory)
    local files = e.files
    local private = module(ctx,"domains.build.private_files")
    return files.exclusive(path.join(e.data,"locks/native-products.lock"),function()
        -- An interrupted new link must not overwrite the previous set's Cargo evidence.
        local work = files.unique(path.join(directory,"targets"))
        local generation = path.filename(work)
        local record = {schema=1,policy=policy,target=target,inputsSha256=private.role_inputs(ctx,e),
            producerSha256=files.file_hash(path.join(ctx.root,definition)),generation=generation,roles={},links={},
            toolchain={cargoSha256=files.file_hash(e.cargo),compilerSha256=files.file_hash(e.rustc),
                linkerSha256=files.file_hash(e.linker)}}
        local products = {}
        for _,role in ipairs(link_order) do
            local source,evidence = link(ctx,e,directory,generation,work,role)
            record.links[role] = evidence
            table.insert(products,{source=source,destination=paths[role],sha256=evidence.sha256})
        end
        local helper = private.prepare_compact(ctx,e,generation)
        local helper_image = path.join(work,"helper",target,"debug",helper.receipt.file)
        assert(helper.cargoImage == helper_image,"Compact helper left its generation's Cargo output")
        for _,role in ipairs(roles_order) do
            local sibling = private.product(helper,path.directory(paths[role]))
            local worker_sha = role == "server" and record.links.worker.sha256 or nil
            local program_sha = record.links[role].sha256
            local pending = path.join(work,role .. ".build.json")
            files.write_record(pending,{role=role,policy=policy,trial=false,target=target,
                features=role == "server" and "server" or "default",inputsSha256=record.inputsSha256,
                program=program_sha,worker=worker_sha,privateHelper=helper.receipt})
            local receipt_sha = files.file_hash(pending)
            record.roles[role] = {programSha256=program_sha,receiptSha256=receipt_sha,
                helperSha256=sibling.sha256,workerSha256=worker_sha}
            table.insert(products,sibling)
            table.insert(products,{source=pending,destination=paths[role] .. ".build.json",sha256=receipt_sha})
        end
        assert(record.inputsSha256 == private.role_inputs(ctx,e) and
            record.producerSha256 == files.file_hash(path.join(ctx.root,definition)) and
            record.toolchain.cargoSha256 == files.file_hash(e.cargo) and
            record.toolchain.compilerSha256 == helper.receipt.compilerSha256 and
            record.toolchain.linkerSha256 == helper.receipt.linkerSha256,"Compact build inputs changed")
        local pending = path.join(work,"publication.json")
        files.write_record(pending,record)
        local publication = path.join(directory,"publication.json")
        local sha = files.file_hash(pending)
        table.insert(products,{source=pending,destination=publication,sha256=sha})
        active(ctx)
        files.publish_set(products,work,function()
            assert(files.file_hash(helper_image) == helper.receipt.sha256,
                "Compact helper differs from its generation's Cargo output")
            roles(ctx,e,sha)
        end)
        print("%s  %s",sha,publication)
        return {publication=publication,sha256=sha}
    end)
end
