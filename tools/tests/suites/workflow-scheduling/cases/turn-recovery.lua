function run(t)
    local f = t.fixture("turn_fixtures")
    f.limited()
    f.review.HelperSlots = {one = 1}
    f.review.FreeHelpers = 1
    f.review.Reconciled = false
    local lost = f.held()
    f.review.Reconciled = true
    f.review.Claims = {f.claim_a, f.claim_c}
    f.review.HelperSlots = {}
    f.review.FreeHelpers = 0
    local result = f.turn()
    return lost and result.Reconcile == false and result.Deferred.C == "claimed"
        and result.Checkpoint ~= nil and result.Checkpoint.Settled == true
        and #t.api.sorted_keys(result.Plan.ByOwner) == 0 and #t.api.sorted_keys(result.Plan.ByHelper) == 0
end
