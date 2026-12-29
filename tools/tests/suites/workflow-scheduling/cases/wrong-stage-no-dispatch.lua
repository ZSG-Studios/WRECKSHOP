function run(t)
    local old = t.api.view(t.newStage .. "\n" .. t.queue, 7)
    local result = t.api.dispatch({View = old, Work = {{Id = "A", EligibleOwners = {"one"}}},
                                   AvailableOwners = {"one"}})
    for _, id in ipairs({"S7-A", "S7-B", "S7-C"}) do
        if old.Products[id].Pin ~= t.view.Products[id].Pin then return false end
    end
    return old.Valid and old.Stage == 7 and old.CurrentStage == 8 and old.Workflow == t.view.Workflow
        and result.Reconcile == true and result.Plan == nil and result.Snapshot == nil
end
