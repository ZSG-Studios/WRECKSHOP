-- Manifest order is the result order. Native checks retain the same generated
-- fixture dependencies whether selected individually or with the entire suite.
local bytes = import("core.base.bytes", {anonymous = true})

-- Reviewed SHA-256 of the only executables Foundry may start: the Blender
-- 5.3.1 Windows installation and its bundled Python. A Blender update needs a
-- reviewed change here. A host without an entry refuses.
local reviewed = {
    windows = {
        Blender = "D576453C48446F461461062EB8EA6C782258B11A76720721DEA98DA3AE5F6084",
        BundledPython = "5D7831ABA3E5D519B5B8950E261450FD76B4F17D2F39E8A6BDB2E1D94E2D8E51",
    },
}

local function groups(state)
    local ctx, data = state.ctx, state.data
    local plan = {installed = {}, source = {}, checks = {}, refusals = {}}
    local seen = {}
    assert(ctx.scope == "suite" or ctx.scope == "case", "Invalid selection scope")
    assert(#ctx.cases == (ctx.scope == "suite" and 13 or 1), "Incomplete Foundry selection")
    for _, row in ipairs(ctx.cases) do
        state.active = row.id .. " [" .. row.file .. "]"
        assert(not ctx.cancelled(), "Cancelled before " .. row.id)
        assert(not seen[row.id] and row.file == "cases/" .. row.id .. ".json", "Wrong file or repeated case")
        seen[row.id] = true
        local spec = data.read(path.join(ctx.suite_dir, row.file))
        assert(data.is_object(spec) and spec.id == row.id and spec.selector == row.id, "Wrong native selector")
        local family, name = row.id:match("^(%a+)%-([a-z0-9%-]+)$")
        local installed = family == "installed"
        local refusal = family == "refusal"
        assert(installed or refusal or family == "source", "Unknown native group")
        local folder = installed and "blender/tests/installed_cases/" or "validation/source_cases/"
        local source = refusal and "tools/pipeline/domains/rendering/foundry.lua"
            or "tools/foundry/" .. folder .. name:gsub("%-", "_") .. ".py"
        assert(spec.source == source and os.isfile(path.join(ctx.root, source)), "Expected native source " .. source)
        if refusal then
            assert(name == "tool-pin" and spec.phase == "refusal" and spec.fixture == nil, "Wrong refusal phase")
            table.insert(plan.refusals, spec)
        elseif installed then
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
        assert(#plan.installed == 9 and #plan.source == 3 and #plan.checks == 2 and #plan.refusals == 1,
            "Foundry inventory changed")
    end
    return plan
end

local function pass_marker(case)
    return "FOUNDRY PASS " .. case.id .. " " .. case.source:sub(#"tools/foundry/" + 1)
end

local function blender_args(...)
    return {"--background", "--factory-startup", "--offline-mode", ...}
end

local function digest(file)
    assert(os.isfile(file) and not os.islink(file) and os.filesize(file) > 0,
        "Missing, empty or linked Foundry file " .. file)
    return hash.sha256(file):upper()
end

local function pin(state, group, name, file)
    local sha = digest(file)
    state.record[group][name] = {path = file, sha256 = sha}
    return sha
end

-- Admit an executable only when its bytes match the reviewed digest. This runs
-- before anything starts it; every start then rechecks the recorded digest.
local function pin_tool(state, name, file)
    local expected = reviewed[state.ctx.host] and reviewed[state.ctx.host][name]
    assert(expected, "No reviewed Foundry digest for " .. name .. " on " .. tostring(state.ctx.host))
    local sha = digest(file)
    assert(sha == expected, "Unreviewed Foundry executable " .. name .. ": " .. file .. " has SHA-256 " .. sha)
    state.record.tools[name] = {path = file, sha256 = sha}
end

-- A real file that is not the reviewed executable must be refused by the same
-- admission the run uses, before any process exists.
local function refused_tool(state, case)
    local other = path.join(state.ctx.suite_dir, "cases", case.id .. ".json")
    local admitted, reason = false, ""
    try {
        function ()
            pin_tool(state, "Blender", other)
            admitted = true
        end,
        catch { function (err) reason = tostring(err) end }
    }
    assert(not admitted and reason:find("Unreviewed Foundry executable Blender", 1, true),
        "Foundry admitted an unreviewed executable: " .. reason)
    assert(not state.record.tools.Blender and #state.record.processes == 0,
        "Refused Foundry executable was recorded or started")
end

-- An inherited variable must not reach the profile every native start uses.
local function cleared_variables(state)
    local planted = {"BLENDER_SYSTEM_SCRIPTS", "PYTHONPATH", "Blender_User_Scripts"}
    local prior = {}
    for _, name in ipairs(planted) do
        prior[name] = os.getenv(name)
        -- Unset first: Windows keeps the spelling of a variable that exists.
        os.setenv(name, "")
        os.setenv(name, state.ctx.suite_dir)
    end
    local env
    try {
        function () env = state.native.profile(path.join(state.dir, "profile-check")) end,
        finally {
            function ()
                for _, name in ipairs(planted) do os.setenv(name, prior[name] or "") end
            end
        }
    }
    for _, name in ipairs({"BLENDER_SYSTEM_SCRIPTS", "PYTHONPATH"}) do
        assert(env[name] == "", "Foundry profile inherited " .. name)
    end
    assert(env.Blender_User_Scripts == env.BLENDER_USER_SCRIPTS,
        "Foundry profile kept an inherited spelling of BLENDER_USER_SCRIPTS")
    local temp = path.join(env.BLENDER_USER_RESOURCES, "tmp")
    assert(env.TEMP == temp and env.TMP == temp and env.TMPDIR == temp and os.isdir(temp),
        "Foundry profile left the temporary directory shared")
end

local function recheck(files)
    for name, file in pairs(files) do
        assert(digest(file.path) == file.sha256, "Changed Foundry evidence " .. name)
    end
end

local function runtime_module(source)
    local module = source:match("^blender/(.+%.py)$")
    if module and not module:match("^tests/") and not ("/" .. module):find("/__pycache__/", 1, true) then
        return module
    end
end

local function installed_files(state, directory)
    local profile = path.join(directory, "blender-user")
    local extensions = path.join(profile, "extensions")
    local repo = path.join(extensions, "user_default")
    local installed_root = path.join(repo, "wreckshop_foundry")
    for _, folder in ipairs({profile, extensions, repo, installed_root}) do
        assert(os.isdir(folder) and not os.islink(folder), "Missing or linked Foundry installation directory")
    end
    local expected = {["blender_manifest.toml"] = state.record.sources["blender/blender_manifest.toml"]}
    for file, sha in pairs(state.record.sources) do
        local module = runtime_module(file)
        if module then expected[module] = sha end
    end
    local observed = {["blender_manifest.toml"] = path.join(installed_root, "blender_manifest.toml")}
    for _, file in ipairs(os.files(path.join(installed_root, "**.py"))) do
        local module = path.relative(file, installed_root):gsub("\\", "/")
        assert(expected[module] and not observed[module], "Unexpected installed Foundry module " .. module)
        observed[module] = file
    end
    assert(expected["__init__.py"], "Missing Foundry entrypoint source pin")
    for file, sha in pairs(expected) do
        assert(observed[file] and digest(observed[file]) == sha, "Installed Foundry source differs: " .. file)
        state.record.artifacts["installed/" .. file] = {path = observed[file], sha256 = sha}
    end
end

local installed_glb_by_case = {
    ["installed-missing-parent"] = false,
    ["installed-material-warning"] = false,
    ["installed-scene-restoration"] = "foundry-props.glb",
    ["installed-prop-geometry"] = "foundry-props.glb",
    ["installed-prop-textures"] = "foundry-props.glb",
    ["installed-prop-clips"] = "foundry-props.glb",
    ["installed-interrupted-export"] = "foundry-props.glb",
    ["installed-rig-skin"] = "foundry-rig.glb",
    ["installed-rig-travel"] = "foundry-rig.glb",
}

local function check_installed_outputs(directory, expected, sentinel)
    local staging = path.join(directory, ".foundry-*")
    assert(#os.dirs(staging) == 0 and #os.files(staging) == 0, "Installed Foundry left export staging behind")
    for _, file in ipairs(os.files(path.join(directory, "*"))) do
        local name = path.filename(file)
        if name:lower():match("%.glb$") then
            assert(expected[name] or name == sentinel, "Unexpected installed Foundry GLB output " .. name)
        end
    end
    if sentinel then
        local file = path.join(directory, sentinel)
        local previous = "previous export"
        assert(os.isfile(file) and not os.islink(file) and os.filesize(file) == #previous
            and io.readfile(file, {encoding = "binary"}) == previous, "Installed Foundry refusal sentinel changed")
    end
end

local function installed_glbs(state, directory, cases)
    local expected, missing_parent = {}, false
    for _, case in ipairs(cases) do
        local file = installed_glb_by_case[case.id]
        assert(file ~= nil, "Missing installed Foundry artifact contract for " .. case.id)
        if file then expected[file] = true end
        if case.id == "installed-missing-parent" then missing_parent = true end
    end
    local sentinel = missing_parent and not expected["foundry-props.glb"] and "foundry-props.glb" or nil
    check_installed_outputs(directory, expected, sentinel)

    -- This receipt is written only after the installed driver disables the add-on
    -- and rechecks the GLB bytes. A refusal-only case can leave a non-GLB sentinel.
    local name = "installed-glbs.sha256.json"
    local receipt_file = path.join(directory, name)
    assert(os.isfile(receipt_file) and not os.islink(receipt_file), "Missing installed Foundry GLB receipt")
    local raw = io.readfile(receipt_file, {encoding = "binary"})
    assert(type(raw) == "string" and #raw > 0, "Empty installed Foundry GLB receipt")
    local receipt = state.data.decode(raw, receipt_file)
    assert(state.data.is_object(receipt), "Expected an installed Foundry GLB digest object")
    for file, sha in pairs(receipt) do
        assert(expected[file], "Unexpected installed Foundry GLB receipt entry " .. file)
        assert(type(sha) == "string" and #sha == 64 and sha:match("^%x+$"),
            "Invalid installed Foundry GLB digest " .. file)
    end
    for file in pairs(expected) do
        assert(receipt[file], "Missing installed Foundry GLB digest " .. file)
        local actual = pin(state, "artifacts", "installed/" .. file, path.join(directory, file))
        assert(actual == receipt[file]:upper(), "Installed Foundry GLB differs from the checked export " .. file)
    end
    state.record.artifacts["installed/" .. name] = {path = receipt_file, sha256 = hash.sha256(bytes(raw)):upper()}
    state.installed_outputs = {directory = directory, expected = expected, sentinel = sentinel}
end

local function installed(state, cases)
    local native = state.native
    local directory = path.join(state.dir, "installed")
    local env = native.profile(directory)
    local source = path.join(state.foundry, "blender")
    local package_source = path.join(directory, "extension-src")
    assert(not os.exists(package_source) and not os.islink(package_source), "Foundry extension source already exists")
    for _, file in ipairs({"blender/README.md", "blender/blender_manifest.toml", "LICENSES/MIT.txt"}) do
        assert(state.record.sources[file], "Missing Foundry package input " .. file)
    end
    os.mkdir(package_source)
    local documents = {
        ["blender/README.md"] = "README.md",
        ["blender/blender_manifest.toml"] = "blender_manifest.toml",
        ["LICENSES/MIT.txt"] = "LICENSE.txt",
    }
    for file, sha in pairs(state.record.sources) do
        local name = documents[file] or runtime_module(file)
        if name then
            local original = file == "LICENSES/MIT.txt" and path.join(state.ctx.root, file)
                                                         or path.join(state.foundry, file)
            local copy = path.join(package_source, name)
            os.mkdir(path.directory(copy))
            assert(not os.exists(copy) and not os.islink(copy), "Foundry extension source copy already exists")
            assert(digest(original) == sha, "Changed Foundry package input " .. file)
            os.cp(original, copy)
            assert(digest(copy) == sha, "Foundry package source copy differs " .. name)
        end
    end
    local zip = path.join(directory, "wreckshop_foundry-0.1.0.zip")
    native.execute(state, "build", state.blender, blender_args("--command", "extension", "build",
        "--source-dir", package_source, "--output-dir", directory), env, cases)
    pin(state, "artifacts", "installedArchive", zip)
    native.execute(state, "install", state.blender, blender_args("--command", "extension", "install-file",
        "--repo", "user_default", "--no-prefs", zip), env, cases)
    recheck(state.record.artifacts)
    installed_files(state, directory)
    local expected = {}
    for _, case in ipairs(cases) do expected[pass_marker(case)] = true end
    local driver = path.join(source, "tests", "headless.py")
    native.selected(state, "installed", state.blender,
        blender_args("--python-exit-code", "1", "--python", driver, "--", directory), env, cases, expected)
    installed_glbs(state, directory, cases)
    installed_files(state, directory)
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
    local generation_error
    try {
        function ()
            native.selected(state, "generate", state.blender,
                blender_args("--python-exit-code", "1", "--python", driver, "--", directory), env, cases, expected)
        end,
        catch { function (err) generation_error = tostring(err) end }
    }
    local produced = {}
    for _, marker in ipairs(state.record.receipts) do produced[marker] = true end
    local artifact_errors = state.data.array()
    for name in pairs(fixtures) do
        local marker = "FOUNDRY GENERATED source-" .. name .. " validation/source_cases/"
            .. name:gsub("%-", "_") .. ".py"
        if produced[marker] then
            try {
                function ()
                    local blend = pin(state, "artifacts", name .. ".blend", path.join(directory, name .. ".blend"))
                    local glb = pin(state, "artifacts", name .. ".glb", path.join(directory, name .. ".glb"))
                    local receipt_file = path.join(directory, name .. ".sha256.json")
                    assert(os.isfile(receipt_file) and not os.islink(receipt_file), "Missing original generated digest")
                    local raw = io.readfile(receipt_file, {encoding = "binary"})
                    assert(type(raw) == "string" and #raw > 0, "Empty original generated digest")
                    local receipt = state.data.decode(raw, receipt_file)
                    assert(state.data.is_object(receipt) and type(receipt.blend) == "string" and type(receipt.glb) == "string"
                        and receipt.blend:upper() == blend and receipt.glb:upper() == glb,
                        "Generated Foundry receipt disagrees for " .. name)
                    state.record.artifacts[name .. ".sha256.json"] =
                        {path = receipt_file, sha256 = hash.sha256(bytes(raw)):upper()}
                end,
                catch { function (err) table.insert(artifact_errors, tostring(err)) end }
            }
        end
    end
    if #artifact_errors > 0 then state.record.artifact_errors = artifact_errors end
    if generation_error then raise("%s", generation_error) end
    assert(#artifact_errors == 0, artifact_errors[1])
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
        -- Publication waits for all retained input and output digests.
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
    for _, case in ipairs(plan.refusals) do
        state.active = case.id .. " [" .. case.source .. "]"
        refused_tool(state, case)
        cleared_variables(state)
    end
    state.blender = path.absolute(ctx.inputs.Blender, ctx.root)
    assert(os.isfile(state.blender) and os.isexec(state.blender), "Missing Blender executable " .. state.blender)
    pin_tool(state, "Blender", state.blender)
    if #plan.checks > 0 then
        state.python = state.native.python(ctx, state.blender)
        pin_tool(state, "BundledPython", state.python)
    end
    if #plan.installed > 0 then
        installed(state, plan.installed)
        completed(state, plan.installed)
    end
    if #plan.source > 0 then
        generated(state, plan.source, plan.checks)
        completed(state, plan.source)
    end
    completed(state, plan.refusals)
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
    pins["blender/README.md"] = digest(path.join(state.foundry, "blender", "README.md"))
    pins["LICENSES/MIT.txt"] = digest(path.join(state.ctx.root, "LICENSES", "MIT.txt"))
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
                    selected = data.array(), processes = data.array(), receipts = data.array(), tools = {}, artifacts = {}, stage = "selection"}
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
            recheck(record.tools)
            recheck(record.artifacts)
            local installed_outputs = state.installed_outputs
            if installed_outputs then
                check_installed_outputs(installed_outputs.directory, installed_outputs.expected,
                    installed_outputs.sentinel)
            end
            native.recheck_logs(state)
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
    if ctx.on_case then
        for _, case in ipairs(state.results) do ctx.on_case(case) end
    end
    return {suite = ctx.name, scope = ctx.scope, result = "pass", cases = state.results}
end
