-- A selected build can package exactly one reviewed, locked helper. Its
-- consumer reads the sealed build; test has no helper compilation capability.
local role = "workspace/build->workspace/test"
local project = "tools/pipeline/domains/daybreak/native"
local name = "wreckshop-private-files"

local function equal(a,b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function absent(file)
    assert(not os.exists(file) and not os.islink(file),"existing selected helper output " .. file)
end

local function run_id(run)
    assert(type(run) == "string" and run:match("^[%w][%w_.%-]*$") and not run:find("..",1,true),"invalid workspace run")
    return run
end

local function reviewed(data,scope,ticket,owner)
    local approval = scope.privateHelper
    assert(data.is_object(approval) and data.is_object(approval.image),"missing reviewed private-files input")
    local image = approval.image
    local fields = {file=name..".exe",target="x86_64-pc-windows-gnullvm"}
    for _,key in ipairs({"sha256","inputsSha256","manifestSha256","lockSha256","compilerSha256","linkerSha256"}) do
        local value = image[key]
        assert(type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$"),"wrong reviewed "..key)
        fields[key] = value
    end
    assert((ticket.phase == "empty" or ticket.phase == "cache-only") and
        scope.job == ticket.job and scope.phase == ticket.phase and scope.slot == ticket.slot and
        equal(approval,{schema=1,role=role,slot=ticket.slot,job=ticket.job,phase=ticket.phase,
                        ownerRootSha256=owner,image=fields}),"wrong selected private-files approval")
    assert(data.is_array(scope.roots) and data.is_array(scope.retain),"missing reviewed cleanup scope")
    local tree = "build/pipeline/private-files"
    local function beneath(file,dir)
        return file == dir or file:sub(1,#dir+1) == dir.."/"
    end
    for _,file in ipairs({tree,"build/private-files.json","build/debug/"..fields.file,"build/debug/deps/"..fields.file}) do
        local owned = false
        for _,path_name in ipairs(scope.roots) do
            local root = path_name:lower()
            assert(file ~= root and not beneath(root,tree),"overlapping selected helper roots")
            if beneath(file,root) then owned = true end
        end
        assert(owned,"unowned selected helper output "..file)
        for _,path_name in ipairs(scope.retain) do
            local keep = path_name:lower()
            assert(not beneath(file,keep) and not beneath(keep,tree),"retained selected helper output")
        end
    end
    return image
end

-- Strict JSON before any reservation or dispatch. The locked native reader
-- independently reopens both records and checks the actual files and tools.
function preflight(ctx,request,command)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local files = import("tools.pipeline.domains.build.files",opts)
    local backend = import("tools.pipeline.backends."..ctx.host..".verification",opts)
    local prefix = path.join(ctx.root,".data/tmp/validation-lifecycle",request.slot)
    local ticket = request.ticket or data.read(prefix..".ticket.json")
    local file = prefix..".scope.json"
    assert(ticket.slot == request.slot and ticket.job == (request.job or request.ticket.job) and
        files.file_hash(file) == ticket.scopeSha,"wrong validation ticket or scope")
    local scope = data.read(file)
    assert(files.file_hash(file) == ticket.scopeSha,"changed validation scope")
    if command == "build" or command == "test" or (request.ticket and scope.privateHelper ~= nil) then
        reviewed(data,scope,ticket,files.digest(backend.slot_owner(ctx.root)))
    end
    return ticket.scopeSha
end

function bind(ctx,e,request,step,recheck)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local private = import("tools.pipeline.domains.build.private_files",opts)
    local backend = import("tools.pipeline.backends."..e.host..".verification",opts)
    local command = ctx.command
    local selected = ctx.slot
    local base = ctx.data_root
    local ledger = path.join(ctx.root,".data/tmp/validation-lifecycle")
    local slot = path.join(ledger,selected)
    local function read(file)
        local before = e.files.file_hash(file)
        local value = data.read(file)
        assert(before == e.files.file_hash(file),"changed private-files evidence")
        return value,before
    end
    local function log_file(log)
        local escaped = selected:gsub("%-","%%-")
        local nonce = log:match("^"..escaped.."%-step%-([a-f0-9]+)%.log$")
        assert(nonce and #nonce == 32,"wrong private-files step")
        return path.join(ledger,log)
    end
    local active = log_file(request.log)
    local ticket = read(slot..".ticket.json")
    local scope,scopeSha = read(slot..".scope.json")
    local owner = e.files.digest(backend.slot_owner(ctx.root))
    local image = reviewed(data,scope,ticket,owner)
    assert((command == "build" or command == "test") and request.argv[#request.argv] == command and
        (ctx.phase == "empty" or ctx.phase == "cache-only") and e.target_triple == "x86_64-pc-windows-gnullvm" and
        request.task == "ws-slot" and request.offline and request.job == ctx.job and request.slot == selected and
        request.scopeSha == scopeSha and ticket.scopeSha == scopeSha and ticket.job == ctx.job and ticket.phase == ctx.phase and
        ticket.slot == selected,
        "reviewed helper does not identify the selected workspace")
    local filename = name..e.exe_suffix
    local published = path.join(e.output,"debug",filename)
    local proof = path.join(e.output,"private-files.json")
    local deps = path.join(e.output,"debug/deps")
    local sibling = path.join(deps,filename)
    local manifest = path.join(ctx.root,project,"Cargo.toml")
    local target = path.join(e.output,"pipeline/private-files",e.host,e.host_arch)
    local api = {}
    local function check()
        assert(not ctx.cancelled() and ctx.command == command and ctx.slot_driver.isolated and
            ctx.slot_driver.task == "ws-slot" and ctx.offline and not ctx.inputs.Fetch and
            ctx.slot == selected and e.slot == selected and e.command == command and e.data == base and
            e.output == path.join(base,"build") and e.cargo_home == path.join(base,"cache/cargo") and
            e.envs.CARGO_NET_OFFLINE == "true" and e.envs.CARGO_HOME == e.cargo_home and
            e.envs.CARGO_TARGET_DIR == e.output and e.envs.WRECKSHOP_VALIDATION_STEP == step and
            os.getenv("WRECKSHOP_VALIDATION_STEP") == step and os.getenv("WRECKSHOP_VALIDATION_JOB") == ctx.job and
            os.getenv("WRECKSHOP_VALIDATION_SLOT") == selected and os.getenv("WRECKSHOP_VALIDATION_DATA") == base,
            "inactive or displaced selected helper")
        assert(e.files.file_hash(slot..".scope.json") == scopeSha and read(slot..".running.json").log == request.log and
            read(path.join(base,".validation-slot.json")).ownerRootSha256 == owner and
            e.files.file_hash(active..".request.json") == step and read(active..".started.json").step == step,
            "inactive private-files step")
        absent(active..".finished.json")
        assert(image.file == filename and image.target == e.target_triple and
            image.manifestSha256 == e.files.file_hash(manifest) and
            image.lockSha256 == e.files.file_hash(path.join(ctx.root,project,"Cargo.lock")) and
            image.inputsSha256 == private.fingerprint(ctx,e) and image.compilerSha256 == e.files.file_hash(e.rustc) and
            image.linkerSha256 == e.files.file_hash(e.linker),"reviewed helper inputs differ")
    end
    local function source(run,log,digest)
        return {schema=1,role=role,slot=selected,job=ctx.job,phase=ctx.phase,ownerRootSha256=owner,
            scopeSha=scopeSha,run=run_id(run),log=log,step=digest,privateHelper=image}
    end
    local function released(staged)
        check()
        local record,recordSha = read(proof)
        local prior = log_file(record.log)
        assert(record.log ~= request.log and record.step ~= step and
            equal(record,source(record.run,record.log,record.step)),"wrong private-files source owner")
        local built,receiptSha = read(path.join(base,"validation/workspace/build",record.run,"result.json"))
        local first,firstSha = read(prior..".request.json")
        local seal = read(prior..".finished.json")
        if staged then
            assert(command == "test" and equal(recheck(),seal),"selected build superseded before test")
        end
        assert(firstSha == record.step and first.log == record.log and first.job == ctx.job and first.slot == selected and
            first.scopeSha == scopeSha and first.offline == true and first.task == "ws-slot" and first.action == "consume" and
            first.argv[#first.argv] == "build" and path.normalize(first.data) == path.normalize(base) and
            read(prior..".started.json").step == record.step and seal.step == record.step and
            seal.privateSourceSha256 == recordSha and seal.privateReceiptSha256 == receiptSha and
            built.run == record.run and built.subject == "workspace/build" and built.result == "pass" and built.exitCode == 0 and
            built.validationSlot == selected and built.validationJob == ctx.job and equal(built.build.privateSource,record) and
            equal(built.build.privateHelper,image) and equal(private.identity(ctx,e,published),image),
            "missing or changed selected build and private-files receipt")
        return record
    end
    local run,logs,work,original,active_args,compiled,executed
    check()
    -- A warm build may share the selected Cargo cache only after the previous
    -- publication has been authenticated. No existing directory seeds a cold build.
    if command == "test" or os.exists(proof) then
        original = released()
    else
        absent(proof)
        absent(published)
        absent(target)
        absent(sibling)
    end
    function api.start(entry,location,dir)
        check()
        assert(not run and entry.subject == "workspace/"..command,"wrong selected workspace claim")
        run,logs,work = run_id(entry.run),dir,location
        assert(logs == path.join(base,"logs",entry.subject,run) and work == path.join(base,"testing",entry.subject,run),
               "wrong selected workspace output")
    end
    function api.begin_compile(argv)
        check()
        assert(command == "build" and not active_args and not compiled and run and e.private_slot == api,
               "unexpected private-files compilation")
        active_args = argv
    end
    function api.authorize(file,argv,options)
        if file ~= manifest then return false end
        check()
        assert(command == "build" and active_args == argv and e.private_slot == api and
            equal(argv,{"build","--offline","--locked","--frozen","--manifest-path",manifest,"--target",e.target_triple,
                "--target-dir",target,"--bin",name,"--message-format=json-render-diagnostics"}) and
            equal(options,{curdir=ctx.root,stdout=path.join(api.logs,"cargo.jsonl"),stderr=path.join(api.logs,"cargo.stderr")}),
            "unexpected private-files Cargo invocation")
        active_args = nil
        return true
    end
    function api.end_compile(receipt)
        check()
        assert(not active_args and not compiled and equal(image,receipt),"private-files result differs from reviewed image")
        compiled = true
    end
    function api.publish(entry)
        check()
        assert(command == "build" and run == entry.run and not compiled,"invalid private-files publication")
        if original then
            assert(equal(original,released()),"warm build source changed")
        else
            absent(proof)
            absent(published)
            absent(target)
        end
        api.logs = path.join(logs,"private-files")
        absent(api.logs)
        e.files.directory(api.logs)
        local prepared = private.selected_build(ctx,e)
        assert(compiled and equal(image,prepared.receipt),"unverified selected helper")
        local product = private.product(prepared,path.directory(published))
        local record = source(run,request.log,step)
        local retained = path.join(api.logs,"source.json")
        e.files.write_record(retained,record)
        local products = {{source=retained,destination=proof,sha256=e.files.file_hash(retained)}}
        if original then
            assert(equal(original,released()),"changed prior publication")
        else
            absent(proof)
            absent(published)
            table.insert(products,1,product)
        end
        e.files.publish_set(products,work)
        assert(equal(private.identity(ctx,e,published),image) and equal(read(proof),record),"selected publication changed")
        entry.build.privateHelper,entry.build.privateSource = image,record
    end
    function api.harness(argv,output)
        check()
        assert(command == "test" and run and not executed and output == e.output and
            equal(argv,{"test","--workspace","--locked","--offline"}),"wrong selected workspace harness")
        return deps
    end
    function api.execute(dir,options,action)
        assert(command == "test" and dir == deps and run and not executed and e.private_slot == api and
            options.stdout == path.join(logs,"test.log") and options.stderr == path.join(logs,"cargo.stderr") and
            equal(options.envs,{BEVY_ASSET_ROOT=work}) and equal(original,released()),"unexpected selected test invocation")
        executed = true
        local record = path.join(logs,"private-files.json")
        absent(record)
        if not os.exists(sibling) then
            absent(sibling)
            e.files.publish(published,sibling,image.sha256)
        end
        assert(equal(private.identity(ctx,e,sibling),image) and equal(original,released(true)),
               "wrong or superseded isolated test sibling")
        e.files.write_record(record,image)
        local isolated = table.copy(options)
        isolated.envs = {BEVY_ASSET_ROOT=work,WRECKSHOP_PRIVATE_HELPER_SHA256=image.sha256}
        local out,err = action(isolated)
        assert(equal(original,released()) and equal(private.identity(ctx,e,sibling),image) and equal(read(record),image),
               "isolated helper changed during test")
        e.private_test = image
        return out,err
    end
    function api.record_test(entry)
        assert(executed and run == entry.run and equal(original,released()),"missing selected test evidence")
        entry.build.privateSource = original
    end
    function api.complete(result)
        check()
        assert(result.run == run and result.subject == "workspace/"..command and result.validationSlot == selected and
            result.validationJob == ctx.job and equal(result.build.privateHelper,image) and equal(result.build.privateSource,read(proof)) and
            equal(private.identity(ctx,e,published),image),"missing selected helper receipt")
        if command == "test" then
            assert(executed and equal(original,released()) and equal(private.identity(ctx,e,sibling),image),"changed selected test output")
        else assert(compiled and equal(result.build.privateSource,source(run,request.log,step)),"wrong build receipt") end
    end
    return api
end
