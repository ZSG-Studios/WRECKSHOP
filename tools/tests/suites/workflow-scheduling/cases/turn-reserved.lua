function run(t)
    local f = t.fixture("turn_fixtures")
    local result = f.turn()
    return result.Deferred.A == "reserved" and result.Deferred.B == "prerequisite"
        and #t.api.sorted_keys(result.Plan.ByOwner) == 0 and result.Checkpoint.Settled == true
end
