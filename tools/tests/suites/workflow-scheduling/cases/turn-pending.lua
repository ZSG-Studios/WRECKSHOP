function run(t)
    local f = t.fixture("turn_fixtures")
    f.pending()
    local result = f.turn()
    if not (result.Deferred.A == "claimed" and result.Deferred.B == "claimed"
        and #t.api.sorted_keys(result.Plan.ByOwner) == 0 and result.Checkpoint.Settled == true) then return false end
    local counts = result.Coverage
    if counts.Scheduled ~= 0 or counts.PickedUp ~= 0 or counts.Complete or counts.Percent ~= nil then return false end

    -- A missing review cannot free an outstanding claim or turn it into pickup.
    f.a.Parallel = nil
    local pending = f.turn()
    if pending.Deferred.A ~= "claimed" or pending.Coverage.UnknownRows ~= 1 or pending.Coverage.PickedUp ~= 0 then
        return false
    end
    f.review.Batch = {{Assignment = "A", PickupPin = t.scope}}
    if not f.held() then return false end
    f.review.Batch = {{Assignment = "A"}, {Assignment = "a"}}
    return f.held()
end
