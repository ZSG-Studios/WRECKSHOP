function run(t)
    local f = t.fixture("planner_fixtures")
    -- Reverse the tied slices so input order cannot stand in for work ID.
    local rows = {f.split[3], f.split[2], f.split[1], f.split[4]}
    local plan = t.api.plan(rows, {"one"}, {one = 2}, {}, 2)
    return f.count(plan.ByOwner) == 1 and plan.ByOwner.one == "Z"
        and f.count(plan.ByHelper) == 1 and #plan.ByHelper.one == 2
        and table.concat(plan.ByHelper.one, ",") == "A,B"
        and #plan.Unmatched == 1 and plan.Unmatched[1] == "C"
end
