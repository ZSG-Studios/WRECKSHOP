function run(t)
    local f = t.fixture("planner_fixtures")
    local plan = t.api.plan(f.split, {"one"}, {one = 2}, {}, 2)
    local ids = {plan.ByOwner.one}
    for _, id in ipairs(plan.ByHelper.one) do ids[#ids + 1] = id end
    for _, id in ipairs(plan.Unmatched) do ids[#ids + 1] = id end
    table.sort(ids)
    return table.concat(ids, ",") == "A,B,C,Z"
end
