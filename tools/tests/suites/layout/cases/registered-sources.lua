local stream_fixture = "fixtures/stream-publication-native.lua"
local stream_cases = {
    ["stream-publication-original-open-snapshot"] = true,
    ["stream-publication-existing-pending-refusal"] = true,
    ["observation-failure-job-accounting-on-drain-failure"] = true,
    ["observation-failure-first-error-precedence"] = true,
    ["observation-failure-unavailable-job-accounting"] = true,
    ["fixed-original-variants-and-default"] = true,
    ["crossed-invalid-and-trailing-fields-refuse"] = true,
    ["ordinary-native-modes-do-not-consume-selected-metadata"] = true,
    ["inherited-selected-original-a-and-b-close-cleanly"] = true,
    ["inherited-default-remains-nul-and-closes-cleanly"] = true,
    ["inherited-invalid-nomination-refuses-and-closes-cleanly"] = true,
}

local function require_source(dir, relative)
    local current = dir
    assert(not os.islink(current), "Linked case source ancestor: " .. current)
    for segment in relative:gmatch("[^/]+") do
        current = path.join(current, segment)
        assert(not os.islink(current), "Linked case source ancestor: " .. current)
    end
    assert(os.isfile(current) and (os.filesize(current) or 0) > 0,
           "Missing or empty case source: " .. current)
end

local function suite_sources(ctx, suite, dir)
    local files = {}
    local prefix = "tools/tests/suites/" .. suite.name .. "/"
    for _, item in ipairs(suite.cases) do
        files[item.file] = true
        local companion = "cases/" .. item.id .. ".lua"
        if item.file == "cases/" .. item.id .. ".json" and item.native_source == prefix .. companion then
            require_source(dir, companion)
            files[companion] = true
        end
        if suite.name == "launch-entry" and stream_cases[item.id] then
            assert(item.native_source == prefix .. stream_fixture,
                   "Wrong stream publication fixture: " .. item.id)
            require_source(dir, stream_fixture)
        end
    end
    for _, extension in ipairs({"lua", "json"}) do
        for _, file in ipairs(os.files(path.join(dir, "cases/**." .. extension), {hidden = true})) do
            if not files[ctx.layout.relative(file, dir)] then raise("Unregistered case: %s", file) end
        end
    end
end

local function source_controls(ctx, work_dir, published)
    local protected = import("lib.lua.pcall", {anonymous = true})
    local target = path.join(work_dir, "link-target")
    local linked = path.join(work_dir, "linked-ancestor")
    local selected
    for _, item in ipairs(published.cases) do
        if item.id == "stream-publication-original-open-snapshot" then selected = item end
    end
    assert(selected, "Missing registered stream publication control")
    local suite = {name = published.name, cases = {selected}}
    local function refuses(directory, message)
        local ok, reason = protected(suite_sources, ctx, suite, directory)
        assert(not ok and tostring(reason):find(message, 1, true),
               "Expected source refusal: " .. message .. " (" .. tostring(reason) .. ")")
    end

    local declaration = path.join(target, selected.file)
    os.mkdir(path.directory(declaration))
    ctx.data.write(declaration, {id = selected.id})
    local fixture = path.join(target, stream_fixture)
    refuses(target, "Missing or empty case source: " .. fixture)
    os.mkdir(path.directory(fixture))
    io.writefile(fixture, "return true\n")
    suite_sources(ctx, suite, target)

    assert(not ctx.cancelled(), "Cancelled before layout source controls")
    if ctx.host == "windows" then
        local backend = import("tools.pipeline.backends.windows.ancestry_fixture", {
            rootdir = ctx.root, anonymous = true
        })
        backend.junction(work_dir, target, linked)
    else
        assert(ctx.host == "linux" or ctx.host == "macos", "Unsupported layout source control host")
        os.ln(target, linked)
    end
    assert(os.islink(linked) and os.isfile(path.join(linked, stream_fixture)),
           "Linked fixture source was not observable")
    refuses(linked, "Linked case source ancestor: " .. linked)

    local stray = path.join(target, "cases", "unregistered-source.lua")
    io.writefile(stray, "return true\n")
    refuses(target, "Unregistered case: " .. stray)
end

local function consumer_source_controls(ctx, work_dir, registered)
    local sources = import("tools.pipeline.core.verification_sources", {rootdir = ctx.root, anonymous = true})
    local protected = import("lib.lua.pcall", {anonymous = true})
    local root = path.join(work_dir, "consumer-sources")
    local suites = path.join(root, "tools/tests/suites")
    local options = {root = root, host = ctx.host, target = ctx.target}
    local inventory = "tools/tests/suites/build-consumers/inventory.json"
    local reference = "tools/tests/suites/build-consumers/consumers.json"
    -- The collector hashes the checkout baseline even when the selected suite
    -- uses only the isolated declarations below.
    os.mkdir(path.join(root, "tools/tests"))
    io.writefile(path.join(root, "xmake.lua"), "-- Isolated source fixture\n")
    -- The collector hashes the build process helper for every suite.
    local helper = path.join(root, "tools/pipeline/domains/build/process.lua")
    os.mkdir(path.directory(helper))
    io.writefile(helper, "-- Isolated source fixture\n")
    for _, relative in ipairs({
        "tools/tests/expected.json", "tools/tests/register.json", "tools/tests/server-groups.json"
    }) do
        ctx.data.write(path.join(root, relative), {fixture = relative})
    end
    for _, relative in ipairs({inventory, reference}) do
        os.mkdir(path.directory(path.join(root, relative)))
        ctx.data.write(path.join(root, relative), {fixture = relative})
    end

    local function create_suite(name, id)
        local published = assert(registered[name], "Missing " .. name)
        local selected = ctx.registry.select_cases({published}, {name .. "/" .. id})[1].cases[1]
        local dir = path.join(suites, name)
        local file = path.join(dir, selected.file)
        os.mkdir(path.directory(file))
        ctx.data.write(file, {id = selected.id})
        io.writefile(path.join(dir, "run.lua"), "return true\n")
        ctx.data.write(path.join(dir, "suite.json"), {schema = 1, name = name,
            coordinator = "run.lua", cases = {{id = selected.id, file = selected.file}}})
        return ctx.registry.read(dir)
    end

    local function exercise(fixture, id, expected, paths)
        local name = fixture.name
        for _, selector in ipairs({name, name .. "/" .. id}) do
            local plan = ctx.registry.select_cases({fixture}, {selector})[1]
            local frozen = sources.capture(options, plan)
            local pins = {}
            for _, pin in ipairs(frozen) do
                assert(not pins[pin.path], "Duplicate source pin " .. pin.path)
                pins[pin.path] = pin.sha256
            end
            local function refuses(action, message)
                local ok, reason = protected(action)
                assert(not ok and tostring(reason):find(message, 1, true),
                       "Expected source refusal: " .. message .. " (" .. tostring(reason) .. ")")
            end
            for _, relative in ipairs(paths) do
                local source = path.join(root, relative)
                if expected[relative] then
                    assert(pins[relative] == hash.sha256(source):upper(), "Wrong source pin for " .. selector)
                    local original = io.readfile(source, {encoding = "binary"})
                    io.writefile(source, original .. "\n", {encoding = "binary"})
                    refuses(function() sources.check(options, plan, frozen, "after dispatch") end,
                            "Registered inputs changed after dispatch for " .. name .. " [" .. relative .. "]")
                    os.rm(source)
                    refuses(function() sources.capture(options, plan) end,
                            "Missing or linked source " .. path.normalize(source))
                    io.writefile(source, original, {encoding = "binary"})
                    sources.check(options, plan, frozen, "after restoration")
                else
                    assert(not pins[relative], "Unexpected source pin for " .. selector .. ": " .. relative)
                end
            end
        end
    end

    exercise(create_suite("build-consumers-built", "adapter-bytes"), "adapter-bytes",
             {[inventory] = true, [reference] = true}, {inventory, reference})
    exercise(create_suite("build-run-history", "upstream-check-staleness"), "upstream-check-staleness",
             {[inventory] = true}, {inventory, reference})

    -- All of these routes compile the shared rendering binary, which embeds
    -- the sibling suite manifests. Change only the isolated performance manifest.
    ctx.data.write(path.join(root, "tools/pipeline/domains/build/catalog.json"), {fixture = "rendering catalog"})
    local cargo = path.join(root, ".cargo", "config.toml")
    os.mkdir(path.directory(cargo))
    io.writefile(cargo, "# Isolated source fixture\n")
    for _, name in ipairs({"rendering-display", "rendering-performance", "rendering-physics"}) do
        local published = assert(registered[name], "Missing " .. name)
        create_suite(name, published.cases[1].id)
    end
    local companions = {
        {"rendering-frames", "blank-window"},
        {"rendering-timing", "authority-timing"},
        {"rendering-frame-evidence", "camera-and-late-writer"},
        {"rendering-frame-native", "closed-manifests-require-agreed-format-before-reading-capture"},
    }
    local fixtures = {}
    for i, route in ipairs(companions) do
        fixtures[i] = create_suite(route[1], route[2])
    end
    local performance = "tools/tests/suites/rendering-performance/suite.json"
    for i, route in ipairs(companions) do
        exercise(fixtures[i], route[2], {[performance] = true}, {performance})
    end
end

function check(ctx, row, work_dir)
    local root = path.join(ctx.root, "tools/tests/suites")
    local registered = {}
    local suites, pending = ctx.registry.discover(ctx.root)
    for _, item in ipairs(pending or {}) do
        raise("Incomplete suite registration for %s (%s)", item.name, item.reason)
    end
    for _, suite in ipairs(suites) do
        if registered[suite.name] then raise("Duplicate suite %s", suite.name) end
        registered[suite.name] = suite
        suite_sources(ctx, suite, path.join(root, suite.name))
    end
    for _, dir in ipairs(os.dirs(path.join(root, "*"))) do
        if not registered[path.filename(dir)] and (os.isfile(path.join(dir, "run.lua")) or os.isdir(path.join(dir, "cases"))) then
            raise("Missing direct suite.json for %s", dir)
        end
    end
    if #ctx.inventory.RequiredSuites == 0 then raise("Empty migrated suite baseline") end
    local required = ctx.layout.unique(ctx.inventory.RequiredSuites, "required suite")
    for name in pairs(registered) do
        if not required[name] then raise("Unexpected registered suite %s", name) end
    end
    for name in pairs(required) do
        if not registered[name] then raise("Missing required suite %s", name) end
    end
    for _, name in ipairs({"layout", "discovery", "verification-contract"}) do
        local expected = ctx.layout.current(ctx.inventory.Suites, name)
        local actual = {}
        for _, item in ipairs(registered[name].cases) do table.insert(actual, item.id) end
        ctx.layout.same(expected.Cases, actual, name)
    end
    source_controls(ctx, work_dir, assert(registered["launch-entry"], "Missing launch-entry suite"))
    consumer_source_controls(ctx, work_dir, registered)
    return true
end
