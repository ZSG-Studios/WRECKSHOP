function run(t)
    local f = t.fixture("planner_fixtures")
    local request = f.busy(true)
    local function eligible_only(plan)
        table.sort(plan.Unmatched)
        return f.count(plan.ByOwner) == 0 and f.count(plan.ByHelper) == 1
            and #plan.ByHelper.one == 2 and table.concat(plan.ByHelper.one, ",") == "A,B"
            and #plan.Unmatched == 2 and table.concat(plan.Unmatched, ",") == "D,Y"
    end
    local released = t.api.dispatch(request)
    if not eligible_only(released.Plan) then return false end

    -- A spare seat must stay idle. D needs another parent and Y needs a primary.
    request.Previous = released.Snapshot
    request.HelperSlots, request.FreeHelpers = {one = 3}, 3
    return eligible_only(t.api.dispatch(request).Plan)
end
