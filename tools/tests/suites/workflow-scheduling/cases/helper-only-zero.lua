function run(t)
    local f = t.fixture("planner_fixtures")
    local request = f.busy(false)
    local function no_seats(plan)
        table.sort(plan.Unmatched)
        return f.count(plan.ByOwner) == 0 and f.count(plan.ByHelper) == 0
            and #plan.Unmatched == 4 and table.concat(plan.Unmatched, ",") == "A,B,D,Y"
    end
    if not no_seats(t.api.dispatch(request).Plan) then return false end

    -- A shared budget alone does not allocate a helper to this supervisor.
    request.FreeHelpers = 2
    return no_seats(t.api.dispatch(request).Plan)
end
