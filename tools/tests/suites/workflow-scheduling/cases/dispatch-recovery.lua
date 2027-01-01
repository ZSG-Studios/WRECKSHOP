function run(t)
    local bundled = t.fixture("dispatch_fixtures")
    bundled.split()
    local bundle = bundled.persist().Ready[1]
    bundled.previous = bundled.turn().Checkpoint
    if not bundled.previous then return false end
    for _, slice in ipairs(bundle.Slices) do
        bundled.delivery.Ledger[slice.Attempt].Envelope = t.api.fingerprint({slice.Attempt})
    end
    if not bundled.held() then return false end
    local f = t.fixture("dispatch_fixtures")
    local first = f.persist()
    if #first.Ready ~= 2 then return false end
    local a = first.Ready[1].Slices[1]
    f.sent(a)
    f.queue = f.queue .. "\n"
    f.review.QueuePin = t.api.pin(f.queue)
    f.delivery.QueuePin = f.review.QueuePin
    f.a.InputPin, f.a.Dispatch.InputPin = t.other, t.other
    f.a.WritePaths = {"src/moved.rs"}
    f.review.Work = {f.b, f.a}
    local restored = f.turn()
    if #restored.Handoff.Ready ~= 0 or restored.Deferred.A ~= "claim-conflict"
        or restored.Deferred.B ~= "claimed" or restored.Handoff.Status[a.Attempt] ~= "SENT" then return false end
    if restored.Handoff.Held.A ~= "input-changed" then return false end
    f.previous = restored.Checkpoint
    local ledger = f.delivery.Ledger
    f.delivery.Ledger = {}
    if not f.held() then return false end
    f.delivery.Ledger = t.api.clone(ledger)
    f.delivery.Ledger[a.Attempt].Events[1].DeliveryId = "replaced"
    if not f.held() then return false end
    f.delivery.Ledger = ledger
    f.delivery.Ledger[a.Attempt].Work.Thread = "other"
    return f.held()
end
