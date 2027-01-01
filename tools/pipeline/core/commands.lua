-- Compatibility routes reuse the same suite selection, preflight and receipts.
local here = os.scriptdir()
local options = import("command_options", {rootdir=here, anonymous=true})
local registry = import("registry", {rootdir=here, anonymous=true})
local aliases = {
    layout={"layout","discovery"}, ["run-history"]={"build-run-history"},
    ["test-validation-lifecycle"]={"build-validation-lifecycle"},
    ["test-live-graph"]={"launch-graph"}, ["test-live-compare"]={"gameplay-compare"},
    ["test-live-observations"]={"gameplay-observations","rendering-display","gameplay-full-plan","gameplay-d29"},
    ["test-live-performance"]={"rendering-performance","rendering-physics"},
    ["test-live-impairment"]={"gameplay-impairment"}, ["test-live-simulator"]={"gameplay-simulator"},
    ["test-live-contact-denial"]={"gameplay-contact-denial","gameplay-contact-encounter",
        "gameplay-contact-presenter","gameplay-contact-lifecycle"},
    ["test-live-pins"]={"launch-pins"}, ["test-live-trial-routing"]={"launch-trial-routing"},
    ["test-live-rejoin"]={"gameplay-rejoin"}, ["test-live-replacement"]={"gameplay-replacement"},
    ["test-live-variants"]={"gameplay-variants"}, ["test-live-trace"]={"gameplay-trace","gameplay-movement"},
    ["test-live-fixtures"]={"launch-fixtures"}
}

local function closure(ctx)
    local name = "launch-trial-closure"
    local suite = registry.read(path.join(ctx.root, "tools/tests/suites", name))
    assert(#suite.cases == 29 and suite.cases[18].id == "zero-positive-descriptor",
           "Trial closure requires the original boundary after 17 baseline checks")
    local selectors = {}
    for index, row in ipairs(suite.cases) do
        if index == 18 then
            for _, part in ipairs({"sources","occurrences","joint","pair","terminal","retained","baselines"}) do
                table.insert(selectors, "gameplay-trial-" .. part)
            end
        end
        table.insert(selectors, name .. "/" .. row.id)
    end
    return selectors
end

local counts = {client=25, server=48, ["incompatible-client"]=25}

-- One native process per role. Its receipt is scoped to that role only.
function role_plan(ctx, plan)
    local role = ctx.inputs[plan.name].Role
    local rows, prefix = {}, role .. "-"
    for _, row in ipairs(plan.cases) do
        if row.id:sub(1, #prefix) == prefix then table.insert(rows, row) end
    end
    assert(#plan.cases == 98 and #rows == counts[role], "Wrong native trial role count")
    plan.cases, plan.scope, plan.selector = rows, "role", plan.name .. " (" .. role .. ")"
end

function run_role(ctx)
    assert(ctx.name == "launch-trial-rust" and ctx.scope == "role" and counts[ctx.inputs.Role] == #ctx.cases,
           "Expected an exact Rust trial role")
    local data = import("data", {rootdir=here, anonymous=true})
    local module = import("tools.pipeline.domains.launch.trial_rust", {rootdir=ctx.root, anonymous=true})
    local image = module.run_role(ctx)
    local role = ctx.inputs.Role
    local proof = data.read(path.join(ctx.work_dir, "batch-" .. role, "verified.json"))
    assert(proof.role == role and image and image.sha256 and proof.harness.sha256 == image.sha256 and
           data.is_array(proof.cases) and #proof.cases == counts[role], "Incomplete native role receipt")
    local cases = data.array()
    for index, row in ipairs(ctx.cases) do
        local entry = proof.cases[index]
        local spec = data.read(path.join(ctx.suite_dir, row.file))
        assert(entry.id == row.id and entry.file == row.file and entry.test == spec.test and
               entry.source == spec.source and entry.declaration == spec.declaration and
               spec.role == role, "Wrong native identity at " .. row.id)
        table.insert(cases, {id=row.id, file=row.file, result="pass"})
    end
    return {suite=ctx.name, scope="role", cases=cases, result="pass"}
end

local function retention(ctx, flags)
    ctx.label = flags.label
    if flags.keep then
        ctx.keep = tonumber(flags.keep)
        assert(ctx.keep and ctx.keep >= 1 and ctx.keep == math.floor(ctx.keep), "Expected positive run retention")
    end
end

local function alias(ctx, flags, subject)
    local cmd = ctx.command
    if cmd == "test-live-trial-rust" then
        options.restrict(cmd, flags, subject, "offline", "", true)
        assert(counts[subject], "Expected client, server or incompatible-client")
        ctx.inputs = {["launch-trial-rust"]={Role=subject, Offline=true}}
        return {"launch-trial-rust"}
    end
    if aliases[cmd] then flags = options.fixture_inputs(ctx, flags, aliases[cmd]) end
    local explicit = cmd == "test-live-simulator" or cmd == "test-live-contact-denial"
    local extra = cmd == "layout" and "offline label keep" or "offline"
    options.restrict(cmd, flags, subject, explicit and "offline" or "", extra, false)
    ctx.offline = true
    retention(ctx, flags)
    if cmd == "test-live-trial-closure" then return closure(ctx) end
    return aliases[cmd]
end

local build = {
    setup={"fetch"}, doctor={}, list={"language"}, build={"steam label keep","optional"},
    ["build-client"]={}, ["build-server"]={}, ["build-worker"]={}, ["build-incompatible-client"]={},
    ["build-compact-dev"]={},
    ["build-trial-client"]={}, ["build-trial-server"]={}, ["build-trial-incompatible-client"]={},
    ["role-graph"]={}, ["prepare-csharp"]={}, ["test-server"]={"","optional"},
    ["validation-lifecycle"]={"","optional"}, ["init-slot"]={}, ["recover-slot"]={},
    ["complete-slot"]={}, ["slot-consumer"]={},
    ["test-worker"]={}, ["test-world"]={}, ["check-rust-worker"]={}, ["startup-blank"]={},
    test={"steam label keep","optional"}, addons={"language rebuild label keep","optional"},
    check={"language rebuild label keep","optional"}, ["check-addon"]={"rebuild label keep",true},
    website={"label keep","optional"}, consumers={"label keep"}, ["consumers-built"]={"label keep"},
    abi={"label keep"}, target={"label keep"}, world={"label keep"}, startup={"label keep",true},
    upstream={"fetch","optional"}, ["upstream-check"]={"",true}, stale={"","optional"}, package={"","optional"}, notices={"","optional"}
}
local launch = {
    ["play-client"]={"server-address connection-file",true}, ["play-server"]={"bind session-dir",true},
    run={"steam"}, catalog={"steam role review-input-sha256","optional"}
}
local cpu = {["role-graph"]=true, ["build-server"]=true, ["build-worker"]=true, ["test-server"]=true,
             ["build-compact-dev"]=true,
             ["test-worker"]=true, ["test-world"]=true, ["check-rust-worker"]=true, ["startup-blank"]=true}

-- The catalog is data. Preserve the legacy id/name/alias selection and
-- registration order without asking a compiler to list installed tools.
local function list_languages(ctx, value)
    local data = import("data", {rootdir=here, anonymous=true})
    local catalog = data.read(path.join(ctx.root, "tools/pipeline/domains/build/catalog.json"))
    assert(catalog.schema == 1 and data.is_array(catalog.Targets) and #catalog.Targets == 9, "Incomplete language catalog")
    local lookup, selected = {}, {}
    for _, row in ipairs(catalog.Targets) do
        local function bind(name)
            assert(type(name) == "string" and name:match("%S"), "Missing language identifier")
            local key = name:lower()
            assert(not lookup[key] or lookup[key] == row.Id, "Ambiguous language identifier")
            lookup[key] = row.Id
        end
        bind(row.Id)
        bind(row.Name)
        if type(row.Alias) == "string" then bind(row.Alias)
        elseif row.Alias then for _, alias in ipairs(row.Alias) do bind(alias) end end
    end
    for token in (value .. ","):gmatch("(.-),") do
        local key = token:match("^%s*(.-)%s*$"):lower()
        assert(lookup[key], "Unknown language '" .. key .. "'")
        selected[lookup[key]] = true
    end
    for _, row in ipairs(catalog.Targets) do
        if selected[row.Id] then print("%s  %s  %s  %s", row.Id, row.Name, row.Tool, row.Profile) end
    end
end

local function invoke(ctx, domain, flags, subject)
    local file = path.join(here, domain .. ".lua")
    assert(os.isfile(file) and not os.islink(file), "Missing portable command provider for " .. ctx.command)
    ctx.args = options.argv(flags, subject)
    ctx.flags = registry.copy(flags)
    if flags.linker then
        -- Both command providers bind the reviewed pair from argv once.
        assert(ctx.inputs.Linker == nil and ctx.inputs.LinkerSha256 == nil, "Duplicate linker inputs")
    end
    if ctx.slot_fixture then
        -- Exercise the real catalog or guest selector on the disposable copy.
        -- The negative controls supply a refusal in place of a build claim.
        assert(domain == "build" and ctx.cancelled and not ctx.cancelled(), "Inactive validation fixture")
        local scope = {rootdir=ctx.root, anonymous=true}
        if ctx.command == "list" then return import("tools.pipeline.domains.build.workspace", scope).list(ctx) end
        assert(ctx.command == "addons" or ctx.command == "check-addon", "Unexpected fixture command")
        ctx.subject = subject
        local env = import("tools.pipeline.domains.build.environment", scope).resolve(ctx)
        import("tools.pipeline.domains.build.guests", scope).run(ctx, env)
        raise("Accepted invalid fixture selection")
    end
    local module = import(domain, {rootdir=here, anonymous=true})
    assert(type(module.run) == "function", "Missing run(ctx) in " .. file)
    local selection = registry.copy(ctx.server_selection)
    local input_file, digest = ctx.input_file, ctx.input_digest
    if input_file and hash.sha256(input_file) ~= digest then raise("Command input file changed before dispatch") end
    local response = table.pack(module.run(ctx))
    -- Launch rechecks immediately before publishing its terminal result.
    if domain ~= "launch" and input_file and hash.sha256(input_file) ~= digest then
        raise("Command input file changed during dispatch")
    end
    local outcome = response[1]
    -- Non-test providers raise on failure and may return no payload.
    if response.n > 1 or outcome == false or (type(outcome) == "number" and outcome ~= 0) or
       (type(outcome) == "table" and (outcome.success == false or
        (outcome.result ~= nil and outcome.result ~= "pass") or
        (outcome.exitCode ~= nil and outcome.exitCode ~= 0))) then
        raise("Failed %s command %s", domain, ctx.command)
    end
    if ctx.command == "test" or ctx.command:match("^test%-") then
        import("test_results", {rootdir=here, anonymous=true}).confirm(ctx, selection, outcome)
    end
end

-- Keep compatibility aliases on the very same batch preflight and completion path.
local registered = {target="build-target", abi="native-abi", world="native-world", startup="launch-startup",
    ["check-rust-worker"]="build-linux-cpu/check-rust-worker", ["startup-blank"]="build-linux-cpu/startup-blank"}

local function registered_alias(ctx, flags, selector)
    local inputs = ctx.inputs
    local name = selector:match("^[^/]+")
    retention(ctx, flags)
    if name == "native-world" or name == "native-abi" then
        if ctx.label then
            assert(not inputs.RunLabel, "Duplicate RunLabel")
            inputs.RunLabel = ctx.label
        end
        if ctx.keep then
            assert(not inputs.KeepRuns, "Duplicate KeepRuns")
            inputs.KeepRuns = ctx.keep
        end
    end
    if flags.linker then
        assert(inputs.Linker == nil and inputs.LinkerSha256 == nil, "Duplicate linker inputs")
        inputs.Linker, inputs.LinkerSha256 = flags.linker, flags["linker-sha256"]
    end
    ctx.inputs, ctx.offline = {[name]=inputs}, true
    return {selector}
end

function route(ctx, flags, subject, legacy_linux)
    local cmd = ctx.command
    if legacy_linux and ((not cpu[cmd] and cmd ~= "setup" and cmd ~= "doctor") or subject) then
        raise("Unsupported Linux compatibility command or subject")
    end
    if aliases[cmd] or cmd == "test-live-trial-rust" or cmd == "test-live-trial-closure" then
        return alias(ctx, flags, subject)
    end
    if not legacy_linux then flags = options.launch_inputs(ctx, flags) end
    if cmd:match("^live%-") then
        options.check_live(cmd, flags, subject)
        local compact = flags["compact-role-publication-sha256"]
        if compact then
            options.compact_windows(ctx)
            local scenario = cmd == "live-session" and subject or flags["scenario-file"]
            if scenario then
                assert(path.absolute(scenario,ctx.root) == path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/stock.json"),
                       "Compact publication requires the stock movement scenario")
            end
            flags["compact-role-publication-sha256"] = options.compact_digest(compact)
        end
        invoke(ctx, "launch", flags, subject)
        return
    end
    local rule = launch[cmd] or build[cmd]
    if not rule then raise("Unknown workspace command") end
    if cmd == "build-compact-dev" then
        options.compact_windows(ctx)
        options.restrict(cmd, flags, subject, "offline", "diagnostic", false)
        assert(not flags["target-os"] and not flags["target-arch"], "Compact build uses its fixed native target")
        -- Diagnostic mode is already bound in ctx by the entry point.
        invoke(ctx, "build", {offline=true}, nil)
        return
    end
    local linker = (legacy_linux and cpu[cmd]) or flags.linker or flags["linker-sha256"]
    if linker and (not cpu[cmd] or not flags.linker or not path.is_absolute(flags.linker)) then
        raise("Expected a supported CPU command and absolute --linker")
    end
    if cmd == "upstream-check" then
        options.restrict(cmd, flags, subject, "offline", "", true)
        invoke(ctx, "build", flags, subject)
        return
    end
    local allowed = cmd == "upstream" and "inputs " or "offline inputs "
    local required = linker and "linker linker-sha256" or ""
    if cmd == "play-client" or cmd == "play-server" then
        required, allowed = rule[1], "inputs "
    end
    options.restrict(cmd, flags, subject, required, allowed .. (rule[1] or ""), rule[2] or false)
    for _, key in ipairs({"Fetch","fetch","steam","language","label","keep","rebuild","offline"}) do
        if ctx.inputs[key] ~= nil then raise("Supply --%s on the command line", key:lower()) end
    end
    if cmd == "list" and flags.language then return list_languages(ctx, flags.language) end
    if cmd == "validation-lifecycle" or cmd == "init-slot" or cmd == "recover-slot" or
       cmd == "complete-slot" or cmd == "slot-consumer" then
        import("slot", {rootdir=here, anonymous=true}).prepare(ctx, subject)
    end
    if cmd == "startup" then
        local data = import("data", {rootdir=here, anonymous=true})
        local inventory = data.read(path.join(ctx.root, "tools/tests/expected.json"))
        registry.startup(inventory, subject)
    end
    if registered[cmd] then return registered_alias(ctx, flags, registered[cmd]) end
    if cmd == "test-server" then
        assert(ctx.offline, "test-server requires offline mode")
    end
    if cmd == "test-server" and subject then
        ctx.server_selection = import("server_selection", {rootdir=here, anonymous=true}).select_groups(ctx.root, subject)
    end
    local provider = (launch[cmd] or (cmd == "role-graph" and not legacy_linux)) and "launch" or "build"
    invoke(ctx, provider, flags, subject)
end
