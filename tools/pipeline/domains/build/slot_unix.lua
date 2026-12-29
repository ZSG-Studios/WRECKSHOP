-- Read-only checks for Unix lifecycle tools. The native owner alone reserves
-- a slot and holds its lock. No image or digest is learned from an earlier run.
local targets = {
    linux = {arch="x86_64", triple="x86_64-unknown-linux-gnu"},
    macos = {arch="aarch64", triple="aarch64-apple-darwin"}
}

function supported(host, arch, command)
    if not targets[host] or targets[host].arch ~= arch then
        return false, "Unsupported native Unix validation host"
    end
    if command ~= nil and command ~= "setup" and command ~= "doctor" then
        return false, "Unix validation slots support only setup and doctor"
    end
    return true, nil
end

local function digest(value)
    assert(type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$"), "Invalid reviewed SHA-256")
    return value
end

local function exact(data, record, fields)
    assert(data.is_object(record), "Expected a reviewed object")
    for name in pairs(record) do assert(fields[name], "Unexpected reviewed field " .. name) end
    for name in pairs(fields) do assert(record[name] ~= nil, "Missing reviewed field " .. name) end
end

local function label(value)
    return type(value) == "string" and #value <= 24 and value:match("^[a-z][a-z0-9%-]*$")
end

local function absent(name)
    assert(not os.exists(name) and not os.islink(name), "Unexpected validation state " .. name)
end

local function ordinary(name, directory)
    assert(type(name) == "string" and name:sub(1,1) == "/" and path.is_absolute(name) and
           not name:find("[%z\r\n]") and not name:find("//",1,true) and
           not (name .. "/"):find("/../",1,true) and not (name .. "/"):find("/./",1,true) and
           path.normalize(name) == name, "Expected a canonical absolute Unix path")
    assert(not os.islink(name) and ((directory and os.isdir(name)) or (not directory and os.isfile(name))),
           "Missing, linked or invalid Unix path " .. name)
    local parent = path.directory(name)
    while parent ~= "/" do
        assert(parent ~= "" and #parent < #name and os.isdir(parent) and not os.islink(parent),
               "Missing or linked Unix parent " .. parent)
        name, parent = parent, path.directory(parent)
    end
end

local function external(ctx, name, directory)
    ordinary(name, directory)
    local data = path.join(ctx.root, ".data")
    if ctx.host == "macos" then data, name = data:lower(), name:lower() end
    assert(name ~= data and name:sub(1,#data+1) ~= data .. "/", "Unix tools cannot come from checkout data")
end

local function toolset(ctx, data, files, read, scope, owner)
    local tools = scope.slotTools
    local keys = {schema=true,slot=true,job=true,phase=true,ownerRootSha256=true,host=true,arch=true,
                  toolchainSha256=true,xmake=true,git=true,tar=true,linker=true}
    if ctx.host == "macos" then keys.sdkRoot = true end
    exact(data, tools, keys)
    assert(tools.schema == 1 and tools.slot == scope.slot and tools.job == scope.job and tools.phase == scope.phase
           and tools.ownerRootSha256 == owner and tools.host == ctx.host and tools.arch == ctx.host_arch,
           "Reviewed tools belong to another slot, checkout or host")
    local file = path.join(ctx.root, "tools/pipeline/backends", ctx.host, "toolchain.json")
    local pins, sha = read(file)
    assert(sha == digest(tools.toolchainSha256) and pins.Target == targets[ctx.host].triple,
           "Reviewed Unix toolchain changed")
    for _, key in ipairs({"xmake","git","tar","linker"}) do
        local tool = tools[key]
        exact(data, tool, {path=true,sha256=true})
        external(ctx, tool.path, false)
        if key == "git" or key == "tar" then
            assert(path.filename(tool.path) == key, "Unexpected reviewed " .. key)
        elseif key == "xmake" then
            assert(path.filename(tool.path) == "xmake", "Unexpected Xmake program name")
            if ctx.host == "linux" then
                assert(tool.sha256 == pins.Archives.xmake.Sha256:upper(), "Linux Xmake archive pin differs")
            end
        end
        assert(os.filesize(tool.path) > 0 and os.isexec(tool.path) and files.file_hash(tool.path) == digest(tool.sha256),
               "Reviewed Unix program changed " .. key)
    end
    if ctx.host == "macos" then external(ctx, tools.sdkRoot, true) end
    return tools
end

local function command(data, request)
    local argv = request.argv
    assert(request.offline == true and data.is_array(argv) and
           (#argv == 1 or (#argv == 2 and argv[1] == "--offline")), "Unexpected Unix slot arguments")
    local name = argv[#argv]
    assert(type(name) == "string", "Missing Unix slot command")
    return name
end

local function inspect(ctx, request, child)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data", opts)
    local files = import("tools.pipeline.domains.build.files", opts)
    local init = not child and request.ticket ~= nil
    local selected
    if child then
        selected = assert(ctx.command, "Missing selected Unix command")
    elseif not init then
        selected = command(data, request)
    end
    local ok, reason = supported(ctx.host, ctx.host_arch, selected)
    assert(ok, reason)
    assert(ctx.can_execute and ctx.host == ctx.target and ctx.host_arch == ctx.target_arch,
           "Unix slots require the native host")
    local backend = import("tools.pipeline.backends." .. ctx.host .. ".verification", opts)
    local owner = files.digest(backend.slot_owner(ctx.root))
    local name = request.slot
    assert(label(name) and name ~= "admission" and name ~= "lifecycle" and not name:find("--",1,true)
           and name:sub(-1) ~= "-", "Invalid or reserved validation slot")
    local tmp = path.join(ctx.root, ".data/tmp")
    local base = path.join(tmp, "validation-" .. name)
    local ledger = path.join(tmp, "validation-lifecycle")
    local prefix = path.join(ledger, name)
    ordinary(ledger, true)
    local pinned, active_log = {}, nil
    local function read(file)
        ordinary(file, false)
        local raw = io.readfile(file, {encoding="binary"})
        local sha = files.digest(raw)
        local value = data.decode(raw, file)
        assert(data.is_object(value) and files.file_hash(file) == sha, "Changed Unix validation record " .. file)
        pinned[file] = sha
        return value, sha
    end
    local function live()
        assert(not ctx.cancelled or not ctx.cancelled(), "Cancelled Unix validation")
        for _, suffix in ipairs({"-terminal.json",".plan.json",".pending.json",".finished.json"}) do absent(prefix .. suffix) end
        if init then
            absent(base)
            absent(prefix .. ".ticket.json")
        else
            ordinary(base, true)
            absent(path.join(base, "CANCEL"))
        end
        if not child then absent(prefix .. ".running.json") end
        if active_log then
            ordinary(active_log, false)
            absent(active_log .. ".finished.json")
        end
    end
    live()
    local ticket
    if init then
        assert(not request.argv and not request.job and (not request.action or request.action == "init"),
               "Mixed Unix validation requests")
        ticket = request.ticket
    else
        ticket = read(prefix .. ".ticket.json")
    end
    assert(data.is_object(ticket) and ticket.slot == name and label(ticket.job) and
           (init or ticket.job == request.job) and
           (ticket.phase == "empty" or ticket.phase == "cache-only" or ticket.phase == "missing-archive"),
           "Invalid Unix ticket owner or phase")
    for _, key in ipairs({"peak","floor"}) do
        local bytes = ticket[key]
        assert(type(bytes) == "number" and bytes == math.floor(bytes) and bytes <= 9007199254740991
               and bytes >= (key == "peak" and 1 or 0), "Invalid Unix ticket capacity")
    end
    local scope, scope_sha = read(prefix .. ".scope.json")
    assert(scope_sha == digest(ticket.scopeSha) and scope.slot == name and scope.job == ticket.job
           and scope.phase == ticket.phase and (scope.mode == "apply" or scope.mode == "preview")
           and data.is_array(scope.roots) and #scope.roots > 0 and data.is_array(scope.retain)
           and scope.privateHelper == nil, "Unapproved Unix validation scope")
    if not init then
        local file = path.join(base, ".validation-slot.json")
        local marker = read(file)
        exact(data, marker, {schema=true,slot=true,phase=true,ownerRootSha256=true})
        assert(os.filesize(file) <= 4096 and marker.schema == 1 and marker.slot == name
               and marker.phase == ticket.phase and marker.ownerRootSha256 == owner, "Wrong Unix slot registration")
    end
    local tools = toolset(ctx, data, files, read, scope, owner)
    local inputs = ctx.inputs or {}
    if child then
        assert(ctx.phase == ticket.phase and ctx.data_root == base and ctx.offline == true and ctx.cancelled
               and ctx.slot_driver and ctx.slot_driver.isolated == true and ctx.slot_driver.task == "ws-slot"
               and not ctx.subject and #(ctx.args or {}) == 0, "Invalid selected Unix context")
        for key in pairs(inputs) do raise("Unexpected selected Unix override %s", key) end
        assert(os.getenv("WRECKSHOP_VALIDATION_SLOT") == name and os.getenv("WRECKSHOP_VALIDATION_JOB") == ticket.job
               and os.getenv("WRECKSHOP_VALIDATION_DATA") == base and not os.getenv("WRECKSHOP_FIXTURE_TASK")
               and not os.getenv("WRECKSHOP_FIXTURE_RUN"), "Wrong Unix step environment")
        local running = read(prefix .. ".running.json")
        local log = running.log
        local nonce = type(log) == "string" and log:match("^" .. name:gsub("%-", "%%-") .. "%-step%-([a-f0-9]+)%.log$")
        assert(running.slot == name and running.job == ticket.job and nonce and #nonce == 32, "Wrong running Unix step")
        local file = path.join(ledger, log)
        active_log = file
        ordinary(file, false)
        local active, step = read(file .. ".request.json")
        assert(step == digest(os.getenv("WRECKSHOP_VALIDATION_STEP")) and active.action == "consume"
               and active.task == "ws-slot" and active.slot == name and active.job == ticket.job and active.log == log
               and active.scopeSha == scope_sha
               and active.data == base and command(data, active) == selected and active.program == tools.xmake.path
               and active.programSha == tools.xmake.sha256 and active.git == tools.git.path and active.gitSha == tools.git.sha256
               and path.absolute(os.programfile()) == tools.xmake.path and path.absolute(os.projectdir()) == ctx.root,
               "Unix request or launcher differs from the authenticated step")
        absent(file .. ".finished.json")
        -- Environment resolution precedes the native begin operation. The
        -- same binding is read again before finish, with its start marker.
        local started = file .. ".started.json"
        if os.exists(started) or os.islink(started) then
            local marker = read(started)
            exact(data, marker, {step=true})
            assert(marker.step == step, "Different Unix start record")
        end
    else
        assert(not ctx.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT")
               and not os.getenv("WRECKSHOP_VALIDATION_JOB") and not os.getenv("WRECKSHOP_VALIDATION_DATA")
               and not os.getenv("WRECKSHOP_VALIDATION_STEP") and not os.getenv("WRECKSHOP_FIXTURE_TASK")
               and not os.getenv("WRECKSHOP_FIXTURE_RUN"), "Unix parent cannot run inside another slot")
        for _, key in ipairs({"slot","job","phase","scopeSha","peak","floor"}) do
            assert(inputs[key] == nil or inputs[key] == ticket[key], "Changed Unix ticket input " .. key)
        end
        assert((init or not request.action or request.action == "consume") and (not request.task or request.task == "ws-slot")
               and inputs.Linker == tools.linker.path and digest(inputs.LinkerSha256) == tools.linker.sha256
               and inputs.SDKROOT == tools.sdkRoot and inputs.Git == nil, "Unix parent tools differ from the reviewed scope")
    end
    for file, sha in pairs(pinned) do
        ordinary(file, false)
        assert(files.file_hash(file) == sha, "Unix validation record changed during review")
    end
    live()
    return tools,scope_sha
end

function review(ctx, request)
    return inspect(ctx, request, false)
end

function active(ctx)
    return inspect(ctx, {slot=ctx.slot, job=ctx.job}, true)
end
