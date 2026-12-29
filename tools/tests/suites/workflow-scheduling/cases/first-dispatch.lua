function run(t)
    local f = t.fixture("planner_fixtures")
    local first = t.api.dispatch(f.request())
    return first.Reconcile == true and first.Plan.ByOwner.one == "Z"
end
