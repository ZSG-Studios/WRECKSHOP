function run(t)
    local f = t.fixture("planner_fixtures")
    local plan = t.api.plan(f.split, {"one"})
    local function primary_only(result)
        return result and result.ByOwner.one == "Z" and f.count(result.ByOwner) == 1
            and f.count(result.ByHelper) == 0 and #result.Unmatched == 3
            and table.concat(result.Unmatched, ",") == "A,B,C"
    end
    if not primary_only(plan) then return false end

    -- Removing confirmed capacity must replan the same work with the primary still free.
    local request = f.request()
    request.HelperSlots, request.FreeHelpers = {one = 2}, 2
    local expanded = t.api.dispatch(request)
    if not expanded.Snapshot or table.concat(expanded.Plan.ByHelper.one, ",") ~= "A,B" then return false end
    request.Previous = expanded.Snapshot
    request.HelperSlots, request.FreeHelpers = {one = 0}, 0
    local reduced = t.api.dispatch(request)
    return reduced.Reconcile == false and primary_only(reduced.Plan)
end
