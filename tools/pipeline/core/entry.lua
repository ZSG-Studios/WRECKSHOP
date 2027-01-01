-- The public task resolves the real host once. No coordinator is loaded for listing.
local here = os.scriptdir()
local data = import("data", {rootdir = here, anonymous = true})
local registry = import("registry", {rootdir = here, anonymous = true})
local keys = {"offline", "steam", "rebuild", "language", "label", "keep", "fetch", "server-address", "connection-file", "bind", "session-dir", "connection-hooks", "pins-file", "guest-sha256", "compact-role-publication-sha256", "timeout-seconds", "mode", "ordinary-full-fixture-sha256", "contact-denial-fixture-sha256", "incompatible-sha256", "variant", "variant-registry-file", "variant-registry-sha256", "commit", "source-sha256", "scenario-file", "hook-sha256", "protocol-sha256", "log-directory", "interruption-receipt", "peer-expiry-receipt", "full-display-review-input", "full-display-review-input-sha256", "review-input", "review-input-sha256", "trial-mode", "trial-profile-sha256", "trial-mismatch-release", "trial-mismatch-release-sha256", "trial-mismatch-sha256", "role", "test-inputs", "resume-from", "target-os", "target-arch", "inputs", "diagnostic", "linker", "linker-sha256", "sdkroot"}
local test_routes = {["test-list"]=true, ["test-suite"]=true, ["test-case"]=true, ["test-batch"]=true}

local function primary()
    if os.getenv("WRECKSHOP_VALIDATION_SLOT") ~= nil or os.getenv("WRECKSHOP_VALIDATION_JOB") ~= nil
        or os.getenv("WRECKSHOP_VALIDATION_DATA") ~= nil or os.getenv("WRECKSHOP_VALIDATION_STEP") ~= nil
        or os.getenv("WRECKSHOP_FIXTURE_TASK") ~= nil or os.getenv("WRECKSHOP_FIXTURE_RUN") ~= nil then
        raise("This task requires the primary workspace. Isolated validation requires its own reviewed launcher.")
    end
end

local function read_inputs(root, filename)
    if not filename then return {}, nil end
    if type(filename) ~= "string" or not filename:match("%.json$") then raise("Expected an input JSON file") end
    local file = path.absolute(filename, root)
    assert(os.isfile(file) and not os.islink(file), "Expected an ordinary JSON input file")
    local digest = hash.sha256(file)
    local inputs = data.read(file)
    if not data.is_object(inputs) or digest ~= hash.sha256(file) then raise("Changed or invalid JSON input object") end
    return inputs, file, digest
end

local function select_test(command, subject)
    if not subject or subject == "" then raise("Expected a selector for %s", command) end
    local slash = subject:find("/", 1, true)
    if command == "test-suite" and slash then raise("test-suite requires one suite name") end
    if command == "test-case" and not slash then raise("test-case requires one suite/case") end
    if command ~= "test-batch" then return {subject} end
    local result = {}
    for selector in (subject .. ","):gmatch("(.-),") do table.insert(result, selector) end
    return result
end

local function list_suites(root)
    local suites, pending = registry.discover(root, true)
    local invalid, count, server = false, 0, false
    for _, suite in ipairs(suites) do
        count = count + #suite.cases
        if suite.name == "native-rust-server" then server = true end
        print("REGISTERED %s (%d)", suite.name, #suite.cases)
        for _, row in ipairs(suite.cases) do
            print("  %s/%s  %s", suite.name, row.id, row.file)
        end
    end
    for _, item in ipairs(pending) do
        print("%s %s  %s", item.reason:upper(), item.name, item.detail or "no portable registration")
        if item.reason ~= "unported" then invalid = true end
    end
    local inventory = import("rust_inventory", {rootdir=here, anonymous=true})
    local issues = inventory.check(root, suites)
    for _, issue in ipairs(issues) do print("INVALID Rust mapping: %s", issue) end
    if #issues > 0 then invalid = true end
    local missing_groups = 0
    if server then
        local selection = import("server_selection", {rootdir=here, anonymous=true})
        for _, group in ipairs(selection.gaps(root)) do
            missing_groups = missing_groups + 1
            print("UNPORTED test-server/%s  %d missing exact native registrations", group.name, #group.filters)
        end
    end
    print("%d registered suites, %d declared cases, %d incomplete suites, %d incomplete server groups. Listing executes no cases.",
          #suites, count, #pending, missing_groups)
    if invalid or #suites == 0 then raise("Incomplete or invalid test inventory") end
end

local function verify(ctx, selectors)
    if not ctx.offline then raise("Registered test execution requires --offline") end
    if not ctx.can_execute then raise("Cannot execute a suite for a different target") end
    local runner = import("runner", {rootdir=here, anonymous=true})
    local suites = registry.discover(ctx.root, true)
    local plans = registry.select_cases(suites, selectors)
    ctx.route = ctx.command
    if ctx.command == "test-live-trial-rust" then
        import("commands", {rootdir=here, anonymous=true}).role_plan(ctx, plans[1])
    end
    if ctx.input_file and hash.sha256(ctx.input_file) ~= ctx.input_digest then raise("Test inputs changed") end
    import("verification_inputs", {rootdir=here, anonymous=true}).prepare(ctx, plans)
    ctx.work_dir = runner.workspace(ctx.root)
    local parent_cancelled = ctx.cancelled
    ctx.cancelled = function()
        return (parent_cancelled and parent_cancelled()) or os.exists(path.join(ctx.work_dir, "CANCEL")) == true
    end
    return runner.execute(ctx, plans)
end

local function linux_inputs(ctx, selectors, flags)
    if not flags.linker or not path.is_absolute(flags.linker) or not flags["linker-sha256"] or
       #flags["linker-sha256"] ~= 64 or not flags["linker-sha256"]:match("^%x+$") or flags["test-inputs"] then
        raise("Supply only the reviewed --linker and --linker-sha256 pair")
    end
    for _, selector in ipairs(selectors) do
        if selector ~= "build-linux-cpu" and not selector:match("^build%-linux%-cpu/") then
            raise("Linker options apply only to build-linux-cpu")
        end
    end
    ctx.inputs = {["build-linux-cpu"]={Linker=flags.linker, LinkerSha256=flags["linker-sha256"]}}
end

local function dispatch(root, legacy_linux, fixture, cancelled)
    local option = import("core.base.option", {anonymous=true})
    local rules = import("command_options", {rootdir=here, anonymous=true})
    rules.unique(xmake.argv())
    local command = rules.value("command", option.get("command"))
    local subject = rules.value("subject", option.get(legacy_linux and "selector" or "subject"))
    local flags = {}
    for _, key in ipairs(keys) do
        flags[key] = rules.value(key, option.get(key))
    end
    if not fixture then primary() end
    if not command then raise("Specify a supported workspace command") end
    if command == "schedule" then
        assert(not fixture and not legacy_linux and not subject and flags.inputs,
               "Use xmake ws --inputs=<review.json> schedule in the primary checkout")
        for key in pairs(flags) do
            assert(key == "inputs" or key == "offline", "Unexpected scheduling option: " .. key)
        end
        local request, file, digest = read_inputs(root, flags.inputs)
        local bridge = import("domains.scheduling.coordinator",
                              {rootdir=path.join(root, "tools", "pipeline"), anonymous=true})
        bridge.run(root, request, file, digest)
        return
    end
    if flags["resume-from"] then
        assert(not fixture and not legacy_linux and not flags.diagnostic and
               (command == "test-batch" or command == "test-suite" or command == "test-case"),
               "--resume-from requires a primary, non-diagnostic registered test route")
        local id = flags["resume-from"]
        local hex = id:gsub("-", "")
        assert(#hex == 32 and hex:match("^%x+$") and
               id == table.concat({hex:sub(1,8),hex:sub(9,12),hex:sub(13,16),hex:sub(17,20),hex:sub(21)}, "-"),
               "--resume-from expects a verification run UUID")
    end
    if legacy_linux and os.host() ~= "linux" then raise("Use the native Linux compatibility task on Linux") end
    if fixture then assert(command ~= "test-list", "Unexpected isolated listing") end
    if test_routes[command] then
        local execution = command ~= "test-list"
        local compact_case = command == "test-case" and
            (subject == "launch-entry/role-verification-cost" or subject == "launch-entry/private-helper-binding-cost")
        for key in pairs(flags) do
            if key ~= "offline" and not (compact_case and key == "compact-role-publication-sha256") and not (execution and
                (key == "target-os" or key == "target-arch" or key == "test-inputs" or key == "diagnostic" or key == "resume-from"
                    or key == "linker" or key == "linker-sha256")) then
                raise("Unexpected --%s for %s", key, command)
            end
        end
        if command == "test-list" then
            if subject then raise("test-list takes no selector") end
            return list_suites(root)
        end
    end
    local platform = import("platform", {rootdir=here, anonymous=true})
    local ctx = platform.resolve(root, os.host(), flags["target-os"], os.arch(), flags["target-arch"])
    local control
    if fixture then
        local bound = import("slot_fixture", {rootdir=here, anonymous=true})
        if bound.allowed(root, ctx.host, fixture, command, subject, flags) then control = bound.control end
    end
    ctx.root, ctx.command = root, command
    ctx.slot_fixture, ctx.cancelled = fixture, cancelled
    ctx.offline, ctx.diagnostic = flags.offline == true or legacy_linux == true, flags.diagnostic == true
    ctx.resume_from = flags["resume-from"]
    ctx.inputs, ctx.input_file, ctx.input_digest = read_inputs(root, flags["test-inputs"] or flags.inputs)
    if control then control(ctx.inputs) end
    if test_routes[command] then
        if flags["compact-role-publication-sha256"] then
            assert(ctx.offline, "Compact role cost requires --offline")
            rules.compact_windows(ctx)
            ctx.compact_role_publication_sha256 = rules.compact_digest(flags["compact-role-publication-sha256"])
        end
        local selectors = select_test(command, subject)
        if legacy_linux or flags.linker or flags["linker-sha256"] then linux_inputs(ctx, selectors, flags) end
        return verify(ctx, selectors)
    end
    if flags["test-inputs"] or (flags.diagnostic and command ~= "build-compact-dev") then
        raise("Verification options require a test route")
    end
    local commands = import("commands", {rootdir=here, anonymous=true})
    local selectors = commands.route(ctx, flags, subject, legacy_linux)
    if selectors then return verify(ctx, selectors) end
end

-- Xmake can fall back to an ancestor project when an explicit project file is
-- missing. Check the original selection before any workspace command runs.
local function bind_project(root)
    local argv, index = xmake.argv(), 1
    local requested = {}
    while index <= #argv do
        local arg = argv[index]
        local key, value = arg:match("^%-%-(%a+)=(.*)$")
        if arg == "-P" or arg == "-F" then
            key = arg == "-P" and "project" or "file"
            index = index + 1
            value = argv[index]
            assert(value and value:sub(1, 1) ~= "-", "Expected a path for " .. arg)
        elseif arg == "--project" or arg == "--file" then
            raise("Expected %s=path", arg)
        end
        if key == "project" or key == "file" then
            assert(value ~= "" and not requested[key], "Empty or duplicate project selection")
            requested[key] = value
        end
        index = index + 1
    end
    if not requested.project and not requested.file then return end

    local function comparable(value)
        local normalized = path.normalize(value)
        return os.host() == "windows" and normalized:lower() or normalized
    end
    local base = os.workingdir()
    local project = requested.project and path.absolute(requested.project, base)
    local file = requested.file and path.absolute(requested.file, project or base)
    local selected_file = file and os.projectfile()
    assert((not project or comparable(project) == comparable(root)) and
           (not file or (selected_file and comparable(file) == comparable(selected_file))),
           "Requested project does not match selected project")
end

function main_task(root, legacy_linux)
    bind_project(root)
    return dispatch(root, legacy_linux)
end

function fixture_task(root)
    bind_project(root)
    local id, cancelled = import("slot", {rootdir=here, anonymous=true}).fixture(root)
    dispatch(root, false, id, cancelled)
    assert(not cancelled(), "Fixture outlived its isolated consumer")
end
