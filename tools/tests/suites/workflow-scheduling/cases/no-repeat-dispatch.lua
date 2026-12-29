function run(t)
    local f = t.fixture("planner_fixtures")
    local request = f.request()
    local first = t.api.dispatch(request)
    request.Previous = first.Snapshot
    local again = t.api.dispatch(request)
    return first.Plan.ByOwner.one == "Z" and again.Plan == nil
end
