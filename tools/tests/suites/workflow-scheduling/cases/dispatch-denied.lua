function run(t)
    local f = t.fixture("dispatch_fixtures")
    local original = f.persist()
    local a, b = original.Ready[1].Slices[1], original.Ready[2].Slices[1]
    if not f.record(f.event(b, "DENIED")) then return false end
    local relay = f.event(b, "MISSED")
    relay.NoStart, relay.Released = true, true
    if f.record(relay) then return false end
    local pickup = f.sent(a)
    pickup.Kind = "dated-handoff"
    if not f.record(pickup) then return false end
    local returned = f.event(a, "RELEASED")
    returned.Released, returned.DeliveryId = true, pickup.DeliveryId
    if f.record(returned) then return false end
    returned.ProofPin = t.waiterPin
    if not f.record(returned) then return false end
    f.review.UnavailableOwners = {"two"}
    local result = f.turn()
    return result.Deferred.B == "denied" and result.Deferred.A == "already-released"
        and result.Handoff.Status[b.Attempt] == "DENIED" and #result.Handoff.Ready == 0
end
