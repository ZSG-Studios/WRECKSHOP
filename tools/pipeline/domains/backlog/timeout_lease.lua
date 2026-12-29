-- Read the running layout claim. This is the owner process, never a ws-fixture checkout.
local root = path.absolute(os.projectdir())
local core = path.join(root,"tools/pipeline/core")
local data = import("data",{rootdir=core,anonymous=true})
local files = import("files",{rootdir=path.join(root,"tools/pipeline/domains/build"),anonymous=true})

local function absent(file)
    assert(not os.exists(file) and not os.islink(file),"Closed or reused timeout claim")
end

local function directory(base,relative)
    for part in relative:gmatch("[^/]+") do
        base = path.join(base,part)
        assert(os.isdir(base) and not os.islink(base),"Missing or linked layout directory")
    end
    return base
end

-- The slot driver advances exactly once per successful runner receipt.
local function selection(e,run,suite,read)
    local manifest = import("registry",{rootdir=core,anonymous=true}).read(path.join(root,"tools/tests/suites/discovery"))
    local sources = import("verification_sources",{rootdir=core,anonymous=true})
    local saved = read(path.join(suite,"verification-sources.json"))
    assert(saved.suite == "discovery" and saved.scope == "suite" and saved.run == run and
           data.is_array(saved.sources),"Wrong isolated discovery selection")
    local required = {
        ["tools/tests/suites/discovery/cases/guest-timeout.lua"]=true,
        ["tools/pipeline/domains/verification/discovery/sandbox.lua"]=true,
        ["tools/pipeline/domains/backlog/common.lua"]=true,
        ["tools/pipeline/domains/backlog/guest_timeout.lua"]=true,
        ["tools/pipeline/domains/backlog/timeout_lease.lua"]=true
    }
    for _,pin in ipairs(saved.sources) do required[pin.path] = nil end
    assert(table.empty(required),"Missing timeout source identity")
    local options = {root=root,host=e.host,target=e.target}
    local selected
    for _,row in ipairs(manifest.cases) do
        if row.id == "guest-timeout" then
            assert(row.file == "cases/guest-timeout.lua","Displaced timeout fixture")
            selected = true
        elseif selected then
            absent(path.join(suite,row.id))
        else
            local record = read(path.join(directory(suite,row.id),"verification.json"))
            assert(record.suite == saved.suite and record.scope == saved.scope and record.run == run and
                   record.id == row.id and record.file == row.file and record.result == "pass",
                   "Out-of-order discovery timeout fixture")
        end
    end
    assert(selected,"Unregistered timeout fixture")
    return function()
        sources.check(options,manifest,saved.sources,"during discovery/guest-timeout")
    end
end

function open(ctx)
    local e = assert(ctx.backlog_env,"Native fixture processes are forbidden")
    local slot,job = os.getenv("WRECKSHOP_VALIDATION_SLOT"),os.getenv("WRECKSHOP_VALIDATION_JOB")
    local step,base = os.getenv("WRECKSHOP_VALIDATION_STEP"),os.getenv("WRECKSHOP_VALIDATION_DATA")
    assert(ctx.root == root and ctx.name == "native-guests" and not ctx.backlog_producers and
           slot and #slot <= 24 and slot:match("^[a-z][a-z0-9%-]*$") and slot == e.slot and
           job and #job <= 24 and job:match("^[a-z][a-z0-9%-]*$") and
           step and #step == 64 and step:match("^[A-F0-9]+$") and base == e.data and
           base == path.join(root,".data/tmp/validation-" .. slot) and e.command == "layout" and
           e.slot_driver.task == "ws-slot" and e.slot_driver.isolated == true and
           type(e.slot_driver.metadata_directory) == "function" and ctx.cancelled() == false and
           not os.getenv("WRECKSHOP_FIXTURE_TASK") and not os.getenv("WRECKSHOP_FIXTURE_RUN"),
           "Native fixture processes are forbidden")
    for key,dir in pairs({XMAKE_GLOBALDIR="cache/xmake",XMAKE_CONFIGDIR="build/xmake",
                          TMP="tmp",TEMP="tmp",TMPDIR="tmp"}) do
        assert(path.normalize(assert(os.getenv(key))) == path.join(base,dir),"Wrong timeout parent paths")
    end
    local platform = import("platform",{rootdir=core,anonymous=true}).resolve(root,os.host(),nil,os.arch())
    local backend = import("verification",{rootdir=path.join(root,"tools/pipeline/backends",platform.host),anonymous=true})
    assert(platform.can_execute and backend.slot_supported(platform.host_arch,"layout") and
           e.host == platform.host and e.target == platform.target and e.exe_suffix == platform.exe_suffix,
           "Layout is not admitted on this host")
    local ledger = directory(root,".data/tmp/validation-lifecycle")
    directory(root,".data/tmp/validation-" .. slot)
    local pins = {}
    local function read(file)
        local sha = files.file_hash(file)
        local record = data.read(file)
        assert(sha == files.file_hash(file),"Changing timeout input")
        pins[file] = sha
        return record
    end
    local function record(suffix) return path.join(ledger,slot .. suffix) end
    local running,ticket,scope = read(record(".running.json")),read(record(".ticket.json")),read(record(".scope.json"))
    local marker = read(path.join(base,".validation-slot.json"))
    local nonce = running.log:match("^" .. slot:gsub("%-","%%-") .. "%-step%-([a-f0-9]+)%.log$")
    assert(nonce and #nonce == 32 and running.slot == slot and running.job == job and
           ticket.slot == slot and ticket.job == job and scope.slot == slot and scope.job == job and
           ticket.scopeSha == pins[record(".scope.json")] and scope.phase == ticket.phase and
           (ticket.phase == "empty" or ticket.phase == "cache-only" or ticket.phase == "missing-archive") and
           (scope.mode == "apply" or scope.mode == "preview") and data.is_array(scope.roots) and
           #scope.roots > 0 and data.is_array(scope.retain) and marker.schema == 1 and marker.slot == slot and
           marker.phase == ticket.phase and marker.ownerRootSha256 == files.digest(backend.slot_owner(root)),
           "Wrong validation owner or scope")
    local log = path.join(ledger,running.log)
    local request = read(log .. ".request.json")
    local program = path.absolute(os.programfile())
    assert(pins[log .. ".request.json"] == step and request.slot == slot and request.job == job and
           request.task == "ws-slot" and request.action == "consume" and request.offline == true and
           request.log == running.log and request.data == base and read(log .. ".started.json").step == step and
           request.git == e.git and request.program == program and request.programSha == files.file_hash(program),
           "Wrong active layout step")
    local args,command,subject = import("slot",{rootdir=core,anonymous=true}).arguments(request.argv)
    assert(command == "layout" and not subject,"Expected the selected layout command")
    local run = path.filename(path.directory(path.directory(e.root)))
    assert(run:match("^%d%d%d%d%-%d%d%-%d%d_%d%d%-%d%d%-%d%d[%w_%-]*$"),"Invalid layout run")
    local suite = directory(base,"testing/workspace/discovery/" .. run .. "/discovery")
    assert(e.root == directory(suite,"guest-timeout"),"Wrong timeout case root")
    local claim = path.join(directory(base,"tmp/run-claims"),run)
    local started = read(path.join(directory(base,"logs/workspace/discovery/" .. run),"started.json"))
    local expected = {"xmake","ws","layout"}
    for _,arg in ipairs(args) do
        if arg ~= "--offline" and arg ~= "layout" then table.insert(expected,arg) end
    end
    table.insert(expected,"--offline")
    local time = started.startedAt:sub(1,19):gsub("T","_"):gsub(":","-")
    assert(run:sub(1,19) == time and started.run == run and started.subject == "workspace/discovery" and started.offline == true and
           started.stage == "prepare" and started.build.role == command and data.is_array(started.command) and
           table.concat(started.command,"\0") == table.concat(expected,"\0"),"Wrong layout claim")
    local check_sources = selection(e,run,suite,read)
    local function active()
        -- Bound by Build's slot_metadata.bind to this live suite, run and cancellation callback.
        e.slot_driver.metadata_directory()
        assert(ctx.cancelled() == false and os.isfile(claim) and not os.islink(claim) and
               os.isfile(log) and not os.islink(log) and os.getenv("WRECKSHOP_VALIDATION_STEP") == step and
               os.getenv("WRECKSHOP_VALIDATION_SLOT") == slot and os.getenv("WRECKSHOP_VALIDATION_JOB") == job and
               os.getenv("WRECKSHOP_VALIDATION_DATA") == base and
               files.file_hash(log .. ".started.json") == pins[log .. ".started.json"],
               "Layout timeout claim cancelled")
        for _,suffix in ipairs({"-terminal.json",".pending.json",".finished.json"}) do absent(record(suffix)) end
        absent(log .. ".finished.json")
        absent(path.join(base,"CANCEL"))
        absent(path.join(base,"validation/workspace/discovery",run))
        absent(path.join(e.root,"verification.json"))
    end
    local function check()
        active()
        for file,sha in pairs(pins) do assert(files.file_hash(file) == sha,"Changed timeout claim") end
        check_sources()
        assert(files.file_hash(program) == request.programSha and
               directory(base,"testing/workspace/discovery/" .. run .. "/discovery/guest-timeout") == e.root,
               "Changed layout runtime or case root")
        active()
    end
    return {slot=slot,job=job,step=step,run=run,program=request.programSha},active,check
end
