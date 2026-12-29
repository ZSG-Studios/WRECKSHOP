function run(t)
    local f = t.fixture("planner_fixtures")
    local request = f.busy(true)
    local expanded = t.api.dispatch(request)
    request.Previous = expanded.Snapshot
    request.HelperOnlyParents = {}
    local revoked = t.api.dispatch(request).Plan
    return table.concat(expanded.Plan.ByHelper.one, ",") == "A,B" and
        f.count(revoked.ByOwner) == 0 and f.count(revoked.ByHelper) == 0 and #revoked.Unmatched == 4
end
