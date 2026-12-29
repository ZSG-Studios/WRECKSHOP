function run(t)
    local f = t.fixture("planner_fixtures")
    local request = f.busy(true)
    local expanded = t.api.dispatch(request)
    request.Previous = expanded.Snapshot
    request.Work = {f.split[3]}
    local plan = t.api.dispatch(request).Plan
    return table.concat(expanded.Plan.ByHelper.one, ",") == "A,B" and
        table.concat(plan.ByHelper.one, ",") == "C" and f.count(plan.ByOwner) == 0 and #plan.Unmatched == 0
end
