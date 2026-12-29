function run(t)
    local f = t.fixture("dispatch_fixtures")
    local d = f.delivery
    f.review.Delivery = nil
    if f.turn().Handoff ~= nil then return false end
    f.review.Delivery = d
    for _, key in ipairs({"ActiveTurn", "CrossChat", "Delegation", "Reconciled", "AuthorityPin",
                          "QueuePin", "RosterPin", "Ledger", "Root", "BatchId", "Stage"}) do
        local value = d[key]
        d[key] = nil
        if not f.held() then return false end
        d[key] = value
    end
    f.a.Dispatch.By = "Warden"
    f.b.Dispatch.Reserved = false
    local held = f.turn()
    if #held.Handoff.Ready ~= 0 or held.Deferred.A ~= "dispatch-scope"
        or held.Deferred.B ~= "dispatch-scope" then return false end
    f.split()
    f.a.Dispatch.By, d.Helpers = "MAIN", false
    f.c.Id = "0"
    local only = f.turn().Handoff.Ready
    return #only == 1 and #only[1].Slices == 1 and only[1].Slices[1].Work.Id == "A"
end
