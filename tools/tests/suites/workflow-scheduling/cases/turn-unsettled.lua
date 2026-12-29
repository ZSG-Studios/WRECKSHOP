function run(t)
    local f = t.fixture("turn_fixtures")
    f.recovered()
    local first = t.api.dispatch({View = t.view, Work = {f.a}, AvailableOwners = {"one"}})
    f.previous = first.Snapshot
    if first.Plan.ByOwner.one ~= "A" or first.Snapshot == nil or not f.held() then return false end
    f.previous = nil
    f.save()
    f.previous.Products["S7-A"] = true
    return f.held()
end
