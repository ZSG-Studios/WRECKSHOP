function run(t)
    local f = t.fixture("turn_fixtures")
    f.contested()
    local claims = f.review.Claims
    claims[#claims + 1] = {Id = "H", Owner = "two", Helper = false, WritePaths = {"SRC\\A.RS"}}
    local result = f.turn()
    return result.Deferred.A == "claim-conflict" and result.Deferred.H == "claim-conflict"
        and result.Plan.ByOwner.three == "G"
end
