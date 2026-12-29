function run(t)
    local f = t.fixture("planner_fixtures")
    local request = f.busy(true)
    request.Previous = t.api.dispatch(request).Snapshot
    request.AvailableOwners = {"two"}
    request.Work[#request.Work + 1] = {Id = "P", EligibleOwners = {"two"}}
    request.HelperSlots = {one = 1, two = 1}
    local split = t.api.dispatch(request)
    local plan = split.Plan
    table.sort(plan.Unmatched)
    if not (f.count(plan.ByOwner) == 1 and plan.ByOwner.two == "P"
        and f.count(plan.ByHelper) == 2 and table.concat(plan.ByHelper.one, ",") == "A"
        and table.concat(plan.ByHelper.two, ",") == "D"
        and table.concat(plan.Unmatched, ",") == "B,Y") then return false end

    -- Charge even unused allocations. An omitted budget grants zero seats.
    request.Previous = split.Snapshot
    request.Work = {f.split[3]}
    request.HelperSlots = {one = 2, two = 1}
    local reason = "Invalid or overbooked helper allocation"
    if not t.refuses(function() t.api.dispatch(request) end, reason) then return false end
    request.HelperSlots, request.FreeHelpers = {one = 1}, nil
    return t.refuses(function() t.api.dispatch(request) end, reason)
        and t.refuses(function() t.api.plan(f.split, {"one"}, {one = 1}) end, reason)
        and t.refuses(function() t.api.plan(f.split, {"one"}, {one = 2, two = 1}, {"two"}, 2) end, reason)
end
