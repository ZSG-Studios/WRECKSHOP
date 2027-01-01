-- A selected producer may write only below its own group and ordinal in the active slot.
-- The real check runs on an invented slot tree inside this case directory. No lease or process.
local names = {"WRECKSHOP_VALIDATION_DATA", "WRECKSHOP_VALIDATION_SLOT", "WRECKSHOP_VALIDATION_JOB"}

local function controls(ctx, root)
    local fixtures = import("tools.pipeline.domains.launch.fixtures", {rootdir=ctx.root, anonymous=true})
    local protected = import("lib.lua.pcall", {anonymous=true})
    local group = "observations-and-projection-rows"
    local slot = path.join(root, ".data/tmp/validation-x")
    local runs = path.join(slot, "testing/multiplayer/launch-fixtures")
    local suite = path.join(runs, "r/launch-fixtures")
    os.setenv(names[1], slot)
    os.setenv(names[2], "x")
    os.setenv(names[3], "x")

    local function producer(name, work, changes)
        local manifest = ctx.registry.read(path.join(ctx.root, "tools/tests/suites", name))
        local child = {
            root=root, slot="x", job="x", data_root=slot, run_id="r", name=name, scope="suite",
            cases=manifest.cases, work_dir=work, cancelled=function() return false end,
            slot_driver={task="ws-slot", isolated=true, invoke_fixture=function() raise("Unexpected producer start") end}
        }
        for key, value in pairs(changes or {}) do child[key] = value end
        return child
    end
    local function refuses(label, child, message)
        local ok, reason = protected(fixtures.isolated_producer_root, child)
        assert(not ok and tostring(reason):find(message, 1, true),
               "Expected refusal of " .. label .. ": " .. message .. " (" .. tostring(reason) .. ")")
    end

    -- Every directory below exists, so a refusal is about the place and not about a missing directory.
    local display, d29 = path.join(suite, group, "2"), path.join(suite, group, "4")
    local ordinary = path.join(root, ".data/validation", group, "4")
    local other_run = path.join(runs, "q/launch-fixtures", group, "4")
    local other_slot = path.join(root, ".data/tmp/validation-y/testing/multiplayer/launch-fixtures/r/launch-fixtures", group, "4")
    for _, dir in ipairs({display, d29, ordinary, other_run, other_slot}) do
        os.mkdir(dir)
        assert(os.isdir(dir), "Missing invented producer directory " .. dir)
    end

    assert(fixtures.isolated_producer_root(producer("rendering-display", display)) == display, "Refused the display root")
    assert(fixtures.isolated_producer_root(producer("gameplay-d29", d29)) == d29, "Refused the D29 root")

    local wrong = "Wrong isolated fixture producer root"
    refuses("an ordinary root", producer("gameplay-d29", ordinary), wrong)
    refuses("another run", producer("gameplay-d29", other_run), wrong)
    refuses("another slot", producer("gameplay-d29", other_slot), wrong)
    refuses("an incomplete selection", producer("gameplay-d29", d29, {cases={}}), wrong)
    refuses("the display ordinal", producer("gameplay-d29", display), "Undeclared isolated fixture producer gameplay-d29")
    refuses("the D29 ordinal", producer("rendering-display", d29), "Undeclared isolated fixture producer rendering-display")
    refuses("the suite root", producer("gameplay-d29", suite), "Undeclared isolated fixture producer gameplay-d29")

    local owner = "Wrong launch-fixtures slot ownership"
    refuses("foreign slot data", producer("gameplay-d29", d29, {data_root=path.join(root, ".data/tmp/validation-y")}), owner)
    os.setenv(names[2], "y")
    refuses("a foreign active slot", producer("gameplay-d29", d29), owner)
end

function check(ctx, row, work_dir)
    local prior, failure = {}, nil
    for _, name in ipairs(names) do prior[name] = os.getenv(name) end
    try {
        function() controls(ctx, work_dir) end,
        catch {function(err) failure = tostring(err) end}
    }
    -- Later cases read these variables. An empty value removes one that was not set before.
    for _, name in ipairs(names) do os.setenv(name, prior[name] or "") end
    for _, name in ipairs(names) do assert(os.getenv(name) == prior[name], "Validation environment was not restored: " .. name) end
    if failure then raise("%s", failure) end
    return true
end
