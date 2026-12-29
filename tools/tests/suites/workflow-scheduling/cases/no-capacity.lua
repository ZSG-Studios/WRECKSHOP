function run(t)
    local f = t.fixture("planner_fixtures")
    local plan = t.api.plan(f.bundles, {})
    return f.count(plan.ByOwner) == 0 and f.count(plan.ByHelper) == 0 and #plan.Unmatched == 4
end
