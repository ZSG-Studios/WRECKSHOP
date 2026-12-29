function run(t)
    local f = t.fixture("dispatch_fixtures")
    f.split()
    local envelope = f.persist().Ready[1]
    local a, c = envelope.Slices[1], envelope.Slices[2]
    if f.record(f.event(a, "WORKING")) then return false end
    local pickup = f.sent(a)
    local sent = f.turn().Handoff.Status
    if sent[a.Attempt] ~= "SENT" or sent[c.Attempt] ~= "SENT" then return false end
    local missing = f.delivery.Ledger[c.Attempt]
    f.delivery.Ledger[c.Attempt] = nil
    if not f.held() then return false end
    f.delivery.Ledger[c.Attempt] = missing
    if f.record(f.event(c, "DENIED")) then return false end
    for key, bad in pairs({Kind="spinner", NewTurn=false, Turn="prior-1", InputPin=t.other, Owner="two",
                           Thread="thread-2", ProofPin=t.receipt, DeliveryId="other", Verified=false}) do
        local wrong = t.api.clone(pickup)
        wrong[key] = bad
        if f.record(wrong) then return false end
    end
    if not f.record(pickup) or f.record(pickup) then return false end
    local result = f.turn()
    return result.Handoff.Status[a.Attempt] == "WORKING" and result.Handoff.Status[c.Attempt] == "SENT"
        and result.Handoff.Held.C == "pickup-unconfirmed" and #result.Handoff.Ready == 0
        and result.Coverage.PickedUp == 0
end
