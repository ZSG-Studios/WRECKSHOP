function run(t)
    local bundled = t.fixture("dispatch_fixtures")
    bundled.split()
    local envelope = bundled.persist().Ready[1]
    local left, right = envelope.Slices[1], envelope.Slices[2]
    local unsent = bundled.event(left, "MISSED")
    unsent.NoStart, unsent.Released = true, true
    if bundled.record(unsent) then return false end
    unsent.WholeEnvelope = true
    if not bundled.record(unsent) then return false end
    local disposition = bundled.turn().Handoff
    if disposition.Status[left.Attempt] ~= "MISSED" or disposition.Status[right.Attempt] ~= "MISSED"
        or #disposition.Ready ~= 0 then return false end
    bundled.delivery.Ledger[right.Attempt].Events[1].WholeEnvelope = nil
    if not bundled.held() then return false end
    local f = t.fixture("dispatch_fixtures")
    local original = f.persist()
    local a, b = original.Ready[1].Slices[1], original.Ready[2].Slices[1]
    if not f.record(f.sent(a)) then return false end
    local pending = f.sent(b)
    local missed = f.event(b, "MISSED")
    missed.NoStart, missed.DeliveryId = true, pending.DeliveryId
    if f.record(missed) or #f.turn().Handoff.Ready ~= 0 then return false end
    missed.Released = true
    if f.record(missed) then return false end
    missed.ProofPin = t.scope
    if not f.record(missed) then return false end
    f.review.Claims = {f.claim_a}
    local next_turn = f.persist()
    if #next_turn.Ready ~= 1 or next_turn.Ready[1].Thread ~= "thread-3" then return false end
    local moved = next_turn.Ready[1].Slices[1]
    local stale, stale_reason = f.lookup(original.Ready[2].Thread, b.Envelope)
    local transferred = f.lookup(next_turn.Ready[1].Thread, moved.Envelope)
    if stale or stale_reason ~= "lookup-missing" or not transferred or #transferred.Slices ~= 1
        or transferred.File ~= f.single_file or transferred.Slices[1].Attempt ~= moved.Attempt
        or transferred.Slices[1].Record ~= f.b.Dispatch.Record then return false end
    return moved.Work.Id == "B" and moved.Work.Parent == "two" and moved.Work.Owner == "three"
        and moved.IntegrationOwner == "three"
        and next_turn.Ready[1].Message == "Read"
        and moved.Work.Thread == "thread-3" and moved.Work.Assignment == "B"
        and moved.Work.InputPin == t.waiterPin and moved.Work.WritePaths[1] == "src/b.rs"
        and moved.Work.Requires[1] == f.b.Requires[1] and moved.Work.Objective == "Update B"
        and moved.Work.Record == f.b.Dispatch.Record and moved.Work.Reviewer == "reader"
        and moved.Work.Stop == "release source"
        and moved.Attempt ~= b.Attempt and next_turn.Status[a.Attempt] == "WORKING"
        and next_turn.Status[b.Attempt] == "MISSED" and #f.turn().Handoff.Ready == 0
end
