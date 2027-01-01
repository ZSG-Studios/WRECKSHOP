function run(t)
    local f = t.fixture("dispatch_fixtures")
    f.limited()
    f.review.HelperSlots, f.review.FreeHelpers = {one=1}, 1
    local refused = f.turn()
    if refused.Reconcile ~= true or refused.Handoff ~= nil then return false end

    -- B completed outside this delivery ledger. Only A and C use dispatch.
    f.b.Dispatch = nil
    local h = f.persist()
    local offer = h.Ready[1]
    if #h.Ready ~= 1 or offer.Thread ~= "thread-1" or #offer.Slices ~= 1
        or offer.Slices[1].Work.Id ~= "C" or not offer.Slices[1].Work.Helper then return false end
    local next_turn = f.turn()
    return #next_turn.Handoff.Ready == 0 and next_turn.Deferred.A == "claimed"
        and next_turn.Deferred.B == "completed" and next_turn.Deferred.C == "claimed"
        and #f.review.Claims == 1
end
