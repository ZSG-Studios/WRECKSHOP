function run(t)
    local f = t.fixture("turn_fixtures")
    f.pending()
    f.save()
    f.review.Claims = {f.claim_a}
    f.review.UnavailableOwners = {"two"}
    local result = f.turn()
    return #t.api.sorted_keys(result.Plan.ByOwner) == 1 and result.Plan.ByOwner.three == "B"
        and result.Deferred.A == "claimed"
end
