function run(t)
    local f = t.fixture("turn_fixtures")
    f.limited()
    local result = f.turn()
    if not (result.Deferred.B == "completed" and #result.Plan.Unmatched == 1
        and result.Plan.Unmatched[1] == "C" and result.Checkpoint.Settled == true) then return false end

    -- Keep the completed, claimed and unscheduled originals in the same batch.
    f.previous = result.Checkpoint
    f.review.BatchId = "S7/batch-1"
    f.review.Batch = {
        {Assignment = "A", BatchId = "S7/batch-1", Inputs = {A = t.scope}, ScheduledPin = t.scope, PickupPin = t.other},
        {Assignment = "B", BatchId = "S7/batch-1", Inputs = {B = t.waiterPin}, ScheduledPin = t.receipt, PickupPin = false},
        {Assignment = "C", BatchId = "S7/batch-1", Inputs = {C = t.other}, ScheduledPin = false, PickupPin = false},
        {Assignment = "blocked", BatchId = "S7/batch-1", Inputs = {}}
    }
    local observed = f.turn()
    local partial = observed.Coverage
    if observed.Plan ~= nil or partial.Total ~= 4 or partial.Unassessed ~= 1 or partial.Scheduled ~= 2
        or partial.PickedUp ~= 1 or partial.UnknownScheduled ~= 1 or partial.UnknownPickup ~= 1
        or partial.Percent ~= nil or partial.Met ~= nil then return false end
    f.review.Batch[4].ScheduledPin = false
    local known = f.turn().Coverage
    return known.Complete and known.Percent == 50 and known.Met == false and known.TargetBasisPoints == 9999
        and known.PickedUp == 1 and known.UnknownPickup == 1
end
