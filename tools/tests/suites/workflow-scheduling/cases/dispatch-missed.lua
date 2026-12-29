function run(t)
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
    return moved.Work.Id == "B" and moved.Work.Parent == "two" and moved.Work.Owner == "three"
        and moved.IntegrationOwner == "three"
        and next_turn.Ready[1].Message:find("Integration owner: three.", 1, true)
        and next_turn.Ready[1].Message:find("combined result with two", 1, true)
        and moved.Attempt ~= b.Attempt and next_turn.Status[a.Attempt] == "WORKING"
        and next_turn.Status[b.Attempt] == "MISSED" and #f.turn().Handoff.Ready == 0
end
