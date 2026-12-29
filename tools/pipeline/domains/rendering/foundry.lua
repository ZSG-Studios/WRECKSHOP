-- Manifest order is the result order. Native checks retain the same generated
-- fixture dependencies whether selected individually or with the entire suite.
local function groups(state)
    local ctx, data = state.ctx, state.data
    local plan = {installed = {}, source = {}, checks = {}}
    local seen = {}
    assert(ctx.scope == "suite" or ctx.scope == "case", "Invalid selection scope")
    assert(#ctx.cases == (ctx.scope == "suite" and 12 or 1), "Incomplete Foundry selection")
    for _, row in ipairs(ctx.cases) do
        state.active = row.id .. " [" .. row.file .. "]"
        assert(not ctx.cancelled(), "Cancelled before " .. row.id)
        assert(not seen[row.id] and row.file == "cases/" .. row.id .. ".json", "Wrong file or repeated case")
        seen[row.id] = true
        local spec = data.read(path.join(ctx.suite_dir, row.file))
        assert(data.is_object(spec) and spec.id == row.id and spec.selector == row.id, "Wrong native selector")
        local family, name = row.id:match("^(%a+)%-([a-z0-9%-]+)$")
        local installed = family == "installed"
        assert(installed or family == "source", "Unknown native group")
        local folder = installed and "blender/tests/installed_cases/" or "validation/source_cases/"
        local source = "tools/foundry/" .. folder .. name:gsub("%-", "_") .. ".py"
        assert(spec.source == source and os.isfile(path.join(ctx.root, source)), "Expected native source " .. source)
        if installed then
            assert(spec.phase == "installed" and spec.fixture == nil, "Wrong installed operator phase")
            table.insert(plan.installed, spec)
        else
            if name == "invalid-unit-scale" then
                assert(spec.phase == "operator" and spec.fixture == "wheel-chock", "Invalid unit-scale prerequisite")
            else
                assert((name == "wheel-chock" or name == "lever-rig") and spec.phase == "conformance"
                    and spec.fixture == name, "Invalid conformance fixture")
                table.insert(plan.checks, spec)
            end
            table.insert(plan.source, spec)
        end
        table.insert(state.record.selected, {id = row.id, file = row.file, source = source})
    end
    if ctx.scope == "suite" then
        assert(#plan.installed == 9 and #plan.source == 3 and #plan.checks == 2, "Foundry inventory changed")
    end
    return plan
end

local function pass_marker(case)
    return "FOUNDRY PASS " .. case.id .. " " .. case.source:sub(#"tools/foundry/" + 1)
end

local function blender_args(...)
    return {"--background", "--factory-startup", "--offline-mode", ...}
end

local function nonempty(file)
    assert(os.isfile(file) and os.filesize(file) > 0, "Missing or empty Foundry output " .. file)
end

local function installed(state, cases)
    local native = state.native
    local directory = path.join(state.dir, "installed")
    local env = native.profile(directory)
    local source = path.join(state.foundry, "blender")
    local zip = path.join(directory, "wreckshop_foundry-0.1.0.zip")
    native.execute(state, "build", state.blender, blender_args("--command", "extension", "build",
        "--source-dir", source, "--output-dir", directory), env, cases)
    nonempty(zip)
    native.execute(state, "install", state.blender, blender_args("--command", "extension", "install-file",
        "--repo", "user_default", "--no-prefs", zip), env, cases)
    local expected = {}
    for _, case in ipairs(cases) do expected[pass_marker(case)] = true end
    local driver = path.join(source, "tests", "headless.py")
    native.selected(state, "installed", state.blender,
        blender_args("--python-exit-code", "1", "--python", driver, "--", directory), env, cases, expected)
end

local function generated(state, cases, checks)
    local native = state.native
    local directory = path.join(state.dir, "source")
    local env = native.profile(directory)
    local validation = path.join(state.foundry, "validation")
    local expected, fixtures = {}, {}
    for _, case in ipairs(cases) do
        local fixture = case.fixture
        fixtures[fixture] = true
        local source = "validation/source_cases/" .. fixture:gsub("%-", "_") .. ".py"
        expected["FOUNDRY GENERATED source-" .. fixture .. " " .. source] = true
        if case.phase == "operator" then expected[pass_marker(case)] = true end
    end
    local driver = path.join(validation, "make_fixtures.py")
    native.selected(state, "generate", state.blender,
        blender_args("--python-exit-code", "1", "--python", driver, "--", directory), env, cases, expected)
    for name in pairs(fixtures) do
        nonempty(path.join(directory, name .. ".blend"))
        nonempty(path.join(directory, name .. ".glb"))
    end
    if #checks > 0 then
        expected = {}
        for _, case in ipairs(checks) do expected[pass_marker(case)] = true end
        native.selected(state, "conformance", state.python,
            {"-I", "-B", path.join(validation, "check_glb.py"), directory}, env, checks, expected)
    end
end

-- Publish only after the group's native exit, admissions, receipts and files
-- have all been checked. A GENERATED prerequisite is never a passing case.
local function completed(state, cases)
    local ctx = state.ctx
    for _, case in ipairs(cases) do
        state.active = case.id .. " [" .. case.source .. "]"
        local row = ctx.cases[#state.results + 1]
        assert(row and row.id == case.id, "Foundry evidence is out of manifest order")
        table.insert(state.results, {id = row.id, file = row.file, result = "pass"})
        if ctx.on_case then ctx.on_case({id = row.id, file = row.file, result = "pass"}) end
    end
end

local function execute(state)
    local ctx = state.ctx
    local plan = groups(state)
    local platform = import("platform", {rootdir = path.join(ctx.root, "tools", "pipeline", "core"), anonymous = true})
    local system = platform.resolve(ctx.root, ctx.host, ctx.target, ctx.host_arch, ctx.target_arch)
    assert(system.can_execute, "Foundry requires the native host and architecture")
    assert(ctx.offline == true, "Foundry requires offline execution")
    assert(state.data.is_object(ctx.inputs) and type(ctx.inputs.Blender) == "string"
        and ctx.inputs.Blender:match("%S"), "Supply Blender as a local Blender 5.3 executable path")
    for key in pairs(ctx.inputs) do assert(key == "Blender", "Unexpected Foundry input " .. key) end
    state.blender = path.absolute(ctx.inputs.Blender, ctx.root)
    assert(os.isfile(state.blender) and os.isexec(state.blender), "Missing Blender executable " .. state.blender)
    if #plan.checks > 0 then state.python = state.native.python(ctx, state.blender) end
    if #plan.installed > 0 then
        installed(state, plan.installed)
        completed(state, plan.installed)
    end
    if #plan.source > 0 then
        generated(state, plan.source, plan.checks)
        completed(state, plan.source)
    end
    assert(#state.results == #ctx.cases, "Incomplete Foundry evidence")
end

-- The master captures each selected adapter. Pin the shared drivers and
-- extension files that run inside Blender once across the selected groups.
local function sources(state)
    local pins = {}
    for _, pattern in ipairs({"blender/**.py", "blender/blender_manifest.toml", "validation/**.py"}) do
        for _, file in ipairs(os.files(path.join(state.foundry, pattern))) do
            assert(os.isfile(file) and not os.islink(file), "Missing or linked Foundry input")
            pins[path.relative(file, state.foundry):gsub("\\", "/")] = hash.sha256(file):upper()
        end
    end
    assert(pins["blender/__init__.py"] and pins["blender/blender_manifest.toml"]
           and pins["validation/foundry_selection.py"], "Incomplete Foundry source inventory")
    return pins
end

function run(ctx)
    assert(ctx.name == "rendering-foundry", "Wrong Foundry suite")
    local data = import("data", {rootdir = path.join(ctx.root, "tools", "pipeline", "core"), anonymous = true})
    local native = import("foundry_process", {rootdir = path.join(ctx.root, "tools", "pipeline", "domains", "rendering"),
                                               anonymous = true})
    local dir = path.join(ctx.work_dir, "foundry")
    assert(not os.exists(dir) and not os.islink(dir), "Preserving existing Foundry outputs in " .. dir)
    os.mkdir(dir)
    local record = {suite = ctx.name, scope = ctx.scope, host = ctx.host, target = ctx.target,
                    host_arch = ctx.host_arch, target_arch = ctx.target_arch, result = "incomplete",
                    selected = data.array(), processes = data.array(), receipts = data.array(), stage = "selection"}
    local state = {ctx = ctx, data = data, native = native, dir = dir, record = record, results = data.array(),
                   active = "suite.json", foundry = path.join(ctx.root, "tools", "foundry")}
    try {
        function ()
            record.sources = sources(state)
            data.write(path.join(dir, "started.json"), record)
            execute(state)
            local after = sources(state)
            for file, pin in pairs(record.sources) do assert(after[file] == pin, "Changed Foundry input " .. file) end
            for file in pairs(after) do assert(record.sources[file], "Unexpected Foundry input " .. file) end
            assert(not ctx.cancelled(), "Cancelled before Foundry publication")
        end,
        catch {
            function (err)
                record.result = ctx.cancelled() and "cancelled" or "fail"
                record.error = ctx.name .. "/" .. state.active .. " " .. tostring(err)
                data.write(path.join(dir, "result.json"), record)
                raise("%s", record.error)
            end
        }
    }
    record.result = "pass"
    data.write(path.join(dir, "result.json"), record)
    return {suite = ctx.name, scope = ctx.scope, result = "pass", cases = state.results}
end
