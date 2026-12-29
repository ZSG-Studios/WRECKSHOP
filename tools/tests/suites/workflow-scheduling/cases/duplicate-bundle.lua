function run(t)
    local f = t.fixture("planner_fixtures")
    local work = t.api.clone(f.bundles)
    for _, row in ipairs(f.bundles) do work[#work + 1] = row end
    return t.refuses(function() t.api.plan(work, {"one"}) end, "Missing or duplicate work ID")
end
