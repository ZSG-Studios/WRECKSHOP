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
    return true
end
