function run(t)
    local f = t.fixture("turn_fixtures")
    f.contested()
    f.review.Claims = {f.claim_a}
    local moving = t.api.clone(f.a)
    moving.WritePaths = {"src/c.rs"}
    local work = f.review.Work
    work[#work + 1] = moving
    local result = f.turn()
    return result.Deferred.A == "claim-conflict" and result.Deferred.D == "reserved"
        and result.Plan.ByOwner.three == "G"
end
