local base_roles = {
    "MAIN", "Voice", "Warden", "Watchdog", "Daybreak Lead", "Daybreak Startup",
    "Daybreak Recovery", "Daybreak Evidence", "Engine", "Gameplay", "Client & Studio",
    "Creator SDK", "Build & Tooling", "QA Infrastructure", "QA Evidence", "QA Release"
}

local function roster_slots(t)
    local roles = import("roles", {
        rootdir = path.join(t.api.root, "tools", "pipeline", "domains", "scheduling"), anonymous = true
    })
    local directory, roster = {"## Role directory"}, {"## Codex threads"}
    local expected = {}
    for index, role in ipairs(base_roles) do
        local thread = "base-" .. index
        directory[#directory + 1] = "| Base | " .. role .. " | Fixture owner |"
        roster[#roster + 1] = "| WRECKSHOP · " .. role .. " | `" .. thread .. "` | model | root |"
        if role ~= "Voice" and role ~= "Watchdog" then expected[role] = thread end
    end
    roster[#roster + 1] = "| WRECKSHOP · Core · Server | `retired-server` | model | root |"
    roster[#roster + 1] = "## Temporary specialists"
    roster[#roster + 1] = "| Chat | Thread ID | State | Owner |"
    roster[#roster + 1] = "| --- | :--- | ---: | :---: |"
    local directory_text = table.concat(directory, "\n")
    local roster_text = table.concat(roster, "\n")
    local function specialist(key, task, thread, state)
        return "| WRECKSHOP · " .. key .. " · " .. task .. " | `" .. thread .. "` | " .. state .. " | Engine |"
    end
    local function resolve(rows)
        return roles.resolve(directory_text, roster_text .. "\n" .. table.concat(rows, "\n"))
    end
    local function check(rows, wanted, valid)
        local actual, pool = resolve(rows)
        return type(actual) == "table" and t.api.fingerprint(actual) == t.api.fingerprint(wanted)
            and pool and pool.occupied == #rows and pool.limit == 16 and pool.valid == valid
            and pool.available == (valid and 16 - #rows or 0)
    end
    if not check({}, expected, true) then return false end
    for _, state in ipairs({"reserved", "starting"}) do
        if not check({specialist("WS-701", "Review", "-", state)}, expected, true) then return false end
    end

    local rows = {specialist("WS-701", "Review", "temp-active", "active")}
    local states = {"reserved", "starting", "paused", "retiring"}
    for index = 2, 16 do
        rows[index] = specialist("WS-" .. (700 + index), "Review", "temp-" .. index,
            states[(index - 2) % #states + 1])
    end
    local active = t.api.clone(expected)
    active["WS-701 · Review"] = "temp-active"
    if not check(rows, active, true) then return false end

    -- Restore reuses a previously counted slot and retains its thread and key.
    rows[4] = specialist("WS-704", "Review", "temp-4", "starting")
    if not check(rows, active, true) then return false end
    rows[4] = specialist("WS-704", "Review", "temp-4", "active")
    active["WS-704 · Review"] = "temp-4"
    if not check(rows, active, true) then return false end
    rows[17] = specialist("WS-717", "Review", "-", "reserved")
    if not check(rows, expected, false) then return false end

    local free = t.fixture("turn_fixtures")
    free.directory = directory_text
    free.roster = roster_text .. "\n" .. table.concat(rows, "\n", 1, 16)
    free.review.RosterPin = t.api.pin(free.roster)
    free.review.Work, free.review.Released = {free.b}, free.b.Requires
    free.review.AvailableOwners = {"Engine"}
    free.b.Parallel.Parent, free.b.EligibleOwners = "Engine", {"Engine"}
    local turn = free.turn()
    if turn.Reconcile or not turn.Plan or turn.Plan.ByOwner.Engine ~= "B" then return false end

    -- Cross-category thread/key collisions must preserve disjoint base owners.
    local by_thread = t.api.clone(expected)
    by_thread.MAIN = nil
    if not check({specialist("WS-701", "Review", "base-1", "active")}, by_thread, false) then return false end
    local duplicate = {specialist("WS-701", "Review", "temp-a", "active"),
                       specialist("ws-701", "Review", "temp-b", "paused")}
    if not check(duplicate, expected, false) then return false end
    -- Keep a valid specialist beside each bad row. Ignoring the bad row must fail.
    for _, bad in ipairs({
        specialist("WS-702", "Review", "temp-active", "paused"),
        specialist("WS-702", "Review", "temp-b", "unknown"),
        specialist("WS-702", "Review", "-", "active"),
        "| WRECKSHOP · WS-702 · Review | temp-b | active | Engine |",
        "| --- | invalid | active | Engine |",
        "| Chat | Thread ID | active | Engine |",
        "| --- | --- | --- |"
    }) do
        if not check({rows[1], bad}, expected, false) then return false end
    end
    return true
end

function run(t)
    local f = t.fixture("turn_fixtures")
    f.recovered()
    f.save()
    f.roster = "different"
    if not f.held() then return false end
    f.review.RosterPin = t.api.pin(f.roster)
    if not f.held() then return false end

    -- A current pin does not make a retired parent, a planning role or
    -- a duplicate thread available. Keep independent work and claims.
    local live = t.fixture("turn_fixtures")
    local review = live.review
    live.roster = "## Stopped\n| WRECKSHOP · Core · one | `old` | model | root |\n" ..
        live.roster:gsub("Core · one", "Pipeline · one")
    review.RosterPin = t.api.pin(live.roster)
    review.Work, review.Claims = {live.a, live.b, live.c}, {live.claim_a}
    review.Released, review.ReservedPaths = live.b.Requires, t.api.array()
    review.AvailableOwners = {"two", "three", "Voice"}
    review.HelperOnlyParents, review.HelperSlots, review.FreeHelpers = {"one"}, {one = 1}, 1
    local result = live.turn()
    if not (result.Deferred.A == "claimed" and result.Deferred.C == "parent-unresolved"
        and result.Plan.ByOwner.two == "B" and result.Plan.ByHelper.one == nil) then return false end
    live.c.Parallel.Parent, live.c.EligibleOwners = "Voice", {"Voice"}
    if live.turn().Deferred.C ~= "parent-unresolved" then return false end
    live.roster = live.roster:gsub("thread%-2", "thread-3")
    review.RosterPin = t.api.pin(live.roster)
    if live.turn().Deferred.B ~= "parent-unresolved" then return false end
    live.b.Parallel.Parent, live.b.EligibleOwners = "Daybreak", {"Daybreak"}
    review.AvailableOwners = {"Daybreak"}
    if live.turn().Plan.ByOwner.Daybreak ~= "B" then return false end

    -- One current roster match cannot disambiguate a repeated directory row
    -- or the same queue key under another team. Keep disjoint work ready.
    local ambiguous = t.fixture("turn_fixtures")
    ambiguous.review.ReservedPaths = t.api.array()
    ambiguous.review.Released = ambiguous.b.Requires
    local directory = ambiguous.directory
    local baseline = ambiguous.turn()
    if baseline.Reconcile or not baseline.Plan or baseline.Plan.ByOwner.one ~= "A"
        or baseline.Plan.ByOwner.two ~= "B" then return false end
    for _, row in ipairs({"| Core | one | First owner |", "| Pipeline | ONE | Conflicting owner |"}) do
        ambiguous.directory = directory .. "\n" .. row
        local result = ambiguous.turn()
        if result.Reconcile or result.Deferred.A ~= "parent-unresolved" or not result.Plan
            or result.Plan.ByOwner.one ~= nil or result.Plan.ByOwner.two ~= "B" then return false end
    end

    -- The two Validation chats have different titles and queue keys.
    for _, role in ipairs({"Validation", "Foundry Validation"}) do
        local pair = t.fixture("turn_fixtures")
        pair.directory = pair.directory .. "\n| Foundry | Foundry Validation | Imports |\n| Workflow | Validation | Gates |"
        pair.roster = pair.roster:gsub("## Warden workflow support",
            "| WRECKSHOP · Foundry · Validation | `foundry-id` | model | root |\n## Warden workflow support")
            .. "\n| WRECKSHOP · Workflow · Validation | `workflow-id` | model | root |"
        pair.review.RosterPin = t.api.pin(pair.roster)
        pair.review.Work, pair.review.Released = {pair.b}, pair.b.Requires
        pair.review.AvailableOwners = {role}
        pair.b.Parallel.Parent, pair.b.EligibleOwners = role, {role}
        if pair.turn().Plan.ByOwner[role] ~= "B" then return false end
    end
    return roster_slots(t)
end
