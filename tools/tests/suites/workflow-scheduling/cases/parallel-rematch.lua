function run(t)
    local f = t.fixture("planner_fixtures")
    local owners = t.api.plan(f.bundles, {"one", "two", "three"}).ByOwner
    return f.count(owners) == 3 and owners.two == "A" and
        ((owners.one == "B" and owners.three == "C") or (owners.one == "C" and owners.three == "B"))
end
