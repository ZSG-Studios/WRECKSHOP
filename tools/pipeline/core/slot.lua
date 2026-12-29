-- Only the native lifecycle consumer may dispatch a selected validation step.
-- Ordinary ws commands keep their primary-only environment and output paths.
local here = os.scriptdir()
local data = import("data", {rootdir=here, anonymous=true})
local rules = import("command_options", {rootdir=here, anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})
local actions = {["init-slot"]="init", ["recover-slot"]="recover", ["complete-slot"]="complete",
                 ["slot-consumer"]="consume"}
local steps = {
    ["test-live-fixtures"]={"offline"},
    setup={"offline"}, doctor={"offline"}, layout={"offline label keep"}, build={"offline label keep"},
    test={"offline label keep"}, catalog={"offline","optional"}, check={"offline language rebuild label keep"},
    ["check-addon"]={"offline rebuild label keep",true}, startup={"offline label keep",true}
}

local function key(value)
    return type(value) == "string" and #value <= 24 and value:match("^[a-z][a-z0-9%-]*$")
end

local function label(name)
    assert(key(name) and name ~= "lifecycle" and name ~= "admission" and
           not name:find("--",1,true) and name:sub(-1) ~= "-", "Invalid or reserved validation slot")
end

function validate(command, flags, subject)
    local rule = assert(steps[command], "Unsupported selected validation step")
    for name, value in pairs(flags) do
        assert(name ~= "target-os" and name ~= "target-arch", "Slots use the native host")
        if name == "offline" or name == "rebuild" then
            assert(value == true, "Expected a validation switch")
        else
            assert(type(value) == "string" and value:match("%S") and not value:match("^%s*%-"),
                   "Invalid validation option")
        end
    end
    rules.restrict(command, flags, subject, "", rule[1], rule[2] or false)
    if command == "test-live-fixtures" then
        assert(flags.offline == true and not subject, "Expected the full offline fixture suite")
    end
    if command == "startup" then assert(subject == "blank", "Only blank has the startup suite") end
    if flags.label then
        -- Match the run suffix accepted by the native history owner.
        local name = flags.label
        assert(#name <= 40 and name:match("^[a-z0-9][a-z0-9%-]*$") and
               not name:find("--",1,true) and name:sub(-1) ~= "-", "Invalid validation run label")
    end
    if flags.keep then
        assert(flags.keep:match("^%d+$") and tonumber(flags.keep) > 0 and tonumber(flags.keep) <= 2147483647,
               "Invalid retention count")
    end
end

-- Normalize the native helper's two accepted key-value forms into an
-- unambiguous Xmake argv. No user-selected task, project path or shell.
function arguments(argv)
    assert(data.is_array(argv) and #argv > 0, "Missing selected validation command")
    local option = import("core.base.option", {anonymous=true})
    local flags, names, i = {}, {}, 1
    while i <= #argv do
        local arg = argv[i]
        assert(type(arg) == "string" and arg:match("%S") and not arg:find("%z"), "Invalid validation argument")
        if arg:sub(1,1) == "-" then
            local name, value = arg:match("^%-%-([a-z]+)=(.+)$")
            if not name then
                name = arg:match("^%-%-([a-z]+)$")
                if name == "offline" or name == "rebuild" then value = true
                elseif name == "language" or name == "label" or name == "keep" then
                    i = i + 1
                    value = argv[i]
                end
            end
            assert(name and value and not flags[name], "Unknown or duplicate validation argument")
            -- Reject value options Xmake would reinterpret as booleans
            -- before the controller consumes the job.
            assert(option.boolean(value) == value, "Ambiguous validation option value")
            flags[name] = value
        else
            table.insert(names, arg)
        end
        i = i + 1
    end
    assert(#names >= 1 and #names <= 2, "Expected one validation command and optional subject")
    validate(names[1], flags, names[2])
    local args = rules.argv(flags)
    if flags.offline then table.insert(args, "--offline") end
    for _, name in ipairs(names) do table.insert(args, name) end
    return args, names[1], names[2]
end

local function provider(root)
    -- Only an explicit isolated entry can take ownership. Never call build.run,
    -- launch.run or the primary workspace runner on these environment values.
    local domain = path.join(root,"tools/pipeline/domains/build")
    local lifecycle = import("lifecycle", {rootdir=domain, anonymous=true})
    local driver = import("slot_driver", {rootdir=domain, anonymous=true})
    assert(type(lifecycle.run_slot) == "function" and type(driver.run) == "function",
           "Missing isolated lifecycle provider")
    local build = import("build", {rootdir=here, anonymous=true})
    assert(type(build.run_slot) == "function", "Build has no isolated run_slot(ctx) provider")
    return build.run_slot
end

local function host_binding(ctx)
    assert(ctx.can_execute == true and ctx.host == ctx.target and ctx.host_arch == ctx.target_arch,
           "Validation slots require the native host and architecture")
    return import("verification", {rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host), anonymous=true})
end

local function supported(ctx, command)
    local binding = host_binding(ctx)
    local ok, reason = binding.slot_supported(ctx.host_arch, command)
    assert(ok == true, reason or "No isolated consumer for this host")
    return binding
end

local fields = {
    init = {job=true, phase=true, peak=true, floor=true, scopeSha=true},
    consume = {job=true, argv=true, last=true},
    recover = {scopeSha=true},
    complete = {scopeSha=true, planSha=true}
}

-- A failed child starts teardown. Check the installed providers and
-- registration before consumption, then repeat in the actual slot.
local function suite_selection(ctx, command, subject)
    if command == "test-live-fixtures" then
        assert(ctx.host == "windows" and ctx.host_arch == "x86_64" and not subject, "Unsupported fixture slot")
        import("slot_producers", {rootdir=here, anonymous=true}).registration(ctx.root)
        return
    end
    if command ~= "layout" and command ~= "catalog" and command ~= "startup" then return end
    local root = ctx.root
    local inventory = data.read(path.join(root, "tools/tests/expected.json"))
    local registry = import("registry", {rootdir=here, anonymous=true})
    if command == "layout" then
        for _, name in ipairs({"layout","discovery"}) do
            local manifest = registry.read(path.join(root,"tools/tests/suites",name))
            assert(#manifest.cases == inventory.RegisteredCounts[name], "Incomplete isolated suite " .. name)
        end
        -- Only inspect interfaces here. Each binding validates the live
        -- parent, case, work directory and pins when actually invoked.
        for _, provider in ipairs({
            {"core.build","metadata_env"}, {"domains.build.slot_metadata","bind"},
            {"domains.backlog.refusal","admit"}, {"domains.backlog.refusal","run"},
            {"domains.backlog.timeout_lease","open"}, {"domains.backlog.guest_timeout","bind"},
            {"domains.launch.refusal","bind"}
        }) do
            local module = import("tools.pipeline." .. provider[1], {rootdir=root, anonymous=true})
            assert(type(module[provider[2]]) == "function", "Missing layout provider " .. table.concat(provider,"."))
        end
        return
    end
    local workspace = import("tools.pipeline.domains.launch.workspace", {rootdir=root, anonymous=true})
    assert(type(workspace.selected) == "function" and type(workspace.environment) == "function" and
           type(workspace.child) == "function", "Missing isolated Launch workspace")
    local suite = registry.read(path.join(root,"tools/tests/suites/launch-startup"))
    assert(suite.name == "launch-startup" and #suite.cases == 40 and inventory.RegisteredCounts[suite.name] == 40,
           "Incomplete startup registration")
    if command == "startup" then
        local binding = import("launch", {rootdir=path.join(root,"tools/pipeline/backends",ctx.host), anonymous=true})
        registry.startup(inventory, subject)
        assert(binding.startup().lifetime == true, "Unsupported isolated startup")
        return
    end
    assert(data.is_array(inventory.Catalog) and #inventory.Catalog == 10, "Incomplete catalog inventory")
    local known = {blank=true}
    for _, name in ipairs(inventory.Catalog) do
        assert(type(name) == "string" and name:match("^[a-z0-9%-]+$") and not known[name], "Invalid catalog identity")
        known[name] = true
    end
    assert(subject == nil or known[subject], "Unknown isolated catalog subject")
    local id = "catalog-" .. (subject or "list")
    for _, row in ipairs(suite.cases) do
        if row.id == id then
            assert(row.file == "cases/" .. id .. ".json", "Displaced catalog expectation")
            local spec = data.read(path.join(suite.suite_dir,row.file))
            assert(spec.id == id and spec.kind == "catalog" and spec.item == subject and
                   ((not subject and spec.list == true) or
                    (subject and type(spec.line) == "string" and spec.line:match("%S"))),
                   "Invalid isolated catalog expectation")
            return
        end
    end
    raise("Missing isolated catalog expectation")
end

-- Parse and qualify the exact operation without claiming a job.
-- Only a lifecycle query may omit the command.
function selection(ctx, argv)
    local normalized, command, selected = arguments(argv)
    supported(ctx, command)
    suite_selection(ctx, command, selected)
    return normalized
end

function prepare(ctx, subject)
    local inputs = ctx.inputs
    local action = actions[ctx.command] or subject or inputs.action
    assert(action == "init" or action == "recover" or action == "complete" or action == "consume",
           "Expected native validation lifecycle action")
    assert((inputs.action == nil or inputs.action == action) and (not subject or subject == action),
           "Conflicting validation lifecycle actions")
    local binding = host_binding(ctx)
    local backend = import("build", {rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host), anonymous=true})
    for field, value in pairs(inputs) do
        assert(field == "action" or field == "slot" or fields[action][field] or backend.platform_input(field,value),
               "Unexpected validation lifecycle input " .. field)
    end
    label(inputs.slot)
    local normalized
    if action == "consume" then
        assert(inputs.last == nil or type(inputs.last) == "boolean", "Expected boolean last")
        normalized = selection(ctx, inputs.argv)
    elseif action == "init" then
        supported(ctx)
    end
    -- Recovery and completion need the lifecycle helper but never the
    -- product consumer. Build checks the action, ticket and scope itself.
    if binding.slot_linker() then
        rules.reviewed_linker(inputs)
        if action == "consume" or action == "init" then
            assert(type(backend.slot_review) == "function", "No reviewed slot tool provider")
        end
    end
    if action == "consume" or action == "init" then
        assert(key(inputs.job), "Expected an explicit validation job")
        provider(ctx.root)
        if normalized then inputs.argv = normalized end
        ctx.slot_driver = {task="ws-slot", isolated=true}
    end
end

local function directory(parent, name)
    local dir = path.join(parent, name)
    assert(os.isdir(dir) and not os.islink(dir), "Missing or linked validation directory")
    return dir
end

local function same_path(name, expected)
    local value = os.getenv(name)
    assert(value and path.is_absolute(value) and path.normalize(value) == path.normalize(expected),
           "Wrong selected validation path for " .. name)
end

local function context(root, fixture)
    local name, job = os.getenv("WRECKSHOP_VALIDATION_SLOT"), os.getenv("WRECKSHOP_VALIDATION_JOB")
    label(name)
    assert(key(job) and not os.getenv("WRECKSHOP_FIXTURE_TASK") and not os.getenv("WRECKSHOP_FIXTURE_RUN"),
           "Expected an isolated validation job without fixture overrides")
    local tmp = directory(directory(root,".data"),"tmp")
    local base = directory(tmp, "validation-" .. name)
    local ledger = directory(tmp, "validation-lifecycle")
    same_path("WRECKSHOP_VALIDATION_DATA", base)
    same_path("XMAKE_GLOBALDIR", fixture and path.join(fixture, ".data/global") or path.join(base, "cache/xmake"))
    same_path("XMAKE_CONFIGDIR", fixture and path.join(fixture, ".data/config") or path.join(base, "build/xmake"))
    for _, key in ipairs({"TMP","TEMP","TMPDIR"}) do
        same_path(key, fixture and path.join(fixture,".data/tmp") or path.join(base,"tmp"))
    end
    local platform = import("platform", {rootdir=here, anonymous=true})
    local ctx = platform.resolve(root, os.host(), nil, os.arch())
    ctx.root = root
    local binding = host_binding(ctx)
    local owner = hash.sha256(bytes(binding.slot_owner(root))):upper()
    local outputs = {"tmp","tools","tools/bin","cache","cache/xmake","cache/downloads","cache/cargo",
            "cache/cargo/registry","cache/cargo/git","cache/zig","cache/zig/global","cache/zig/local",
            "cache/dotnet","cache/nuget","cache/nuget/packages","cache/nuget/http","cache/nuget/plugins",
            "build","build/xmake","locks","logs","testing","validation","exports","tmp/run-claims"}
    if binding.slot_linker() then
        for _, name in ipairs({"tmp/home","tmp/config","cache/xdg","tools/rust"}) do table.insert(outputs,name) end
    end
    for _, rel in ipairs(outputs) do
        local dir = path.join(base, rel)
        assert(not os.islink(dir) and (not os.exists(dir) or os.isdir(dir)), "Linked or invalid validation output")
    end
    local function file(suffix) return path.join(ledger, name .. suffix) end
    local pinned = {}
    local function read(source)
        assert(os.isfile(source) and not os.islink(source), "Expected ordinary validation record")
        local digest = hash.sha256(source)
        local record = data.read(source)
        assert(data.is_object(record) and record.slot == name and digest == hash.sha256(source), "Wrong slot record")
        pinned[source] = digest
        return record
    end
    local ticket, running = read(file(".ticket.json")), read(file(".running.json"))
    local scope, marker = read(file(".scope.json")), read(path.join(base, ".validation-slot.json"))
    assert((ticket.phase == "empty" or ticket.phase == "cache-only" or ticket.phase == "missing-archive") and
           (scope.mode == "preview" or scope.mode == "apply") and data.is_array(scope.roots) and #scope.roots > 0 and
           data.is_array(scope.retain) and ticket.job == job and running.job == job and scope.job == job and marker.schema == 1 and
           marker.ownerRootSha256 == owner and marker.phase == ticket.phase and scope.phase == ticket.phase and
           hash.sha256(file(".scope.json")):upper() == ticket.scopeSha, "Mismatched validation owner or scope")
    local nonce = type(running.log) == "string" and running.log:match("^" .. name:gsub("%-", "%%-") .. "%-step%-([a-f0-9]+)%.log$")
    assert(nonce and #nonce == 32, "Wrong validation log identity")
    local log = path.join(ledger, running.log)
    local step = os.getenv("WRECKSHOP_VALIDATION_STEP")
    local request_path = log .. ".request.json"
    local request = read(request_path)
    assert(step and #step == 64 and step == pinned[request_path]:upper() and request.task == "ws-slot" and
           request.action == "consume" and request.job == job and request.log == running.log and
           request.offline == true and path.normalize(request.data) == path.normalize(base),
           "Mismatched selected step request")
    local tools
    if binding.slot_linker() then
        tools = scope.slotTools
        assert(request.scopeSha == ticket.scopeSha and data.is_object(tools) and tools.schema == 1 and
               data.is_object(tools.xmake) and data.is_object(tools.git) and tools.slot == name and
               tools.job == job and tools.phase == ticket.phase and tools.ownerRootSha256 == owner and
               tools.host == ctx.host and tools.arch == ctx.host_arch and request.program == tools.xmake.path and
               request.programSha == tools.xmake.sha256 and request.git == tools.git.path,
               "Selected tool identities differ from the active scope")
    end
    local function cancelled()
        for _, suffix in ipairs({"-terminal.json",".plan.json",".pending.json",".finished.json"}) do
            if os.exists(file(suffix)) or os.islink(file(suffix)) then return true end
        end
        local cancel = path.join(base, "CANCEL")
        if not os.isfile(log) or os.islink(log) or os.exists(cancel) or os.islink(cancel) then return true end
        for source, digest in pairs(pinned) do
            if os.islink(source) or not os.isfile(source) or digest ~= hash.sha256(source) then return true end
        end
        return false
    end
    assert(not cancelled(), "Validation step is inactive or interrupted")
    ctx.slot, ctx.job, ctx.phase = name, job, ticket.phase
    ctx.data_root, ctx.cancelled = base, cancelled
    ctx.slot_driver = {task="ws-slot", isolated=true}
    return ctx, request, log, step, tools
end

-- Only a copied verification project under this running layout step may
-- invoke the fixture task. It has neither a build nor a launcher entry.
function fixture(root)
    local base = assert(os.getenv("WRECKSHOP_VALIDATION_DATA"), "No selected validation workspace")
    local owner = path.directory(path.directory(path.directory(path.normalize(base))))
    local ctx, request, log, step = context(owner, root)
    local _, command = arguments(request.argv)
    supported(ctx, command)
    local relative = path.relative(root, ctx.data_root):gsub("\\", "/")
    local run, suite, id, tail = relative:match("^testing/workspace/discovery/([%w_.%-]+)/([a-z]+)/([a-z%-]+)/(.+)$")
    assert(command == "layout" and run and run ~= "." and run ~= ".." and
           (suite == "discovery" or (suite == "layout" and id == "language-catalog")) and
           (tail == "src" or (id == "nested-checkout" and tail == "src/src")), "Wrong validation fixture")
    local dir = ctx.data_root
    for segment in relative:gmatch("[^/]+") do dir = directory(dir,segment) end
    assert(path.normalize(dir) == path.normalize(root), "Wrong selected checkout")
    directory(directory(dir, ".data"), "tmp")
    local started, finished = log .. ".started.json", log .. ".finished.json"
    local function stopped()
        return ctx.cancelled() or os.islink(started) or not os.isfile(started) or data.read(started).step ~= step
            or os.exists(finished) or os.islink(finished)
    end
    assert(not stopped(), "Inactive validation fixture")
    return id, stopped
end

function main_task(root)
    local option = import("core.base.option", {anonymous=true})
    rules.unique(xmake.argv())
    local command = rules.value("command", option.get("command"))
    local subject = rules.value("subject", option.get("subject"))
    local flags = {}
    for _, key in ipairs({"offline","rebuild","language","label","keep"}) do
        flags[key] = rules.value(key, option.get(key))
    end
    validate(command, flags, subject)
    local ctx, request, log, step, tools = context(root)
    supported(ctx, command)
    suite_selection(ctx, command, subject)
    local raw = rules.argv(flags)
    if flags.offline then table.insert(raw, "--offline") end
    table.insert(raw, command)
    if subject then table.insert(raw, subject) end
    assert(data.is_array(request.argv) and #raw == #request.argv, "Unexpected validation step arguments")
    for i, arg in ipairs(raw) do assert(request.argv[i] == arg, "Changed validation step arguments") end
    for _, suffix in ipairs({".started.json", ".finished.json"}) do
        assert(not os.exists(log .. suffix) and not os.islink(log .. suffix), "Reused isolated validation step")
    end
    ctx.command, ctx.inputs, ctx.args = command, {}, rules.argv(flags, subject)
    ctx.offline = request.offline
    local result = table.pack(provider(root)(ctx))
    assert(not ctx.cancelled() and result.n == 1 and (result[1] == true or
           (data.is_object(result[1]) and result[1].result == "pass" and result[1].exitCode == 0)),
           "Missing or unsuccessful isolated validation result")
    if command == "test" then
        import("test_results",{rootdir=here,anonymous=true}).workspace(ctx,result[1])
    end
    for _, suffix in ipairs({".started.json", ".finished.json"}) do
        local file = log .. suffix
        local marker = data.read(file)
        assert(data.is_object(marker) and marker.step == step, "Missing isolated validation step receipt")
        if tools and suffix == ".finished.json" and (command == "setup" or command == "doctor") then
            import("slot_host",{rootdir=here,anonymous=true}).installation(ctx,request,step,result[1],tools,marker)
        end
    end
end
