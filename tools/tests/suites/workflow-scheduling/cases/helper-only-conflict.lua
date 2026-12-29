function run(t)
    local f = t.fixture("planner_fixtures")
    return t.refuses(function() t.api.plan(f.split, {"one"}, {}, {"one"}) end,
        "Conflicting primary availability")
end
