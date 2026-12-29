function run(t)
    local f = t.fixture("planner_fixtures")
    local plan = t.api.plan(f.bundles, {"one", "two", "three"})
    return #plan.Unmatched == 1 and plan.Unmatched[1] == "D"
end
