function run(t)
    local f = t.fixture("turn_fixtures")
    f.limited()
    f.save()
    f.review.BatchId = "S7/batch-1"
    local proof = {Assignment = "B", BatchId = "S7/batch-1", Inputs = {B = t.waiterPin},
                   ScheduledPin = t.scope, PickupPin = t.receipt}
    f.review.Batch = {{Assignment = "A"}, proof, {Assignment = "C"}}
    if f.turn().Coverage.PickedUp ~= 1 then return false end
    local updated = t.api.clone(f.b)
    updated.InputPin = t.other
    f.review.Work = {f.a, updated, f.c}
    local result = f.turn()
    if not (result.Plan.ByOwner.three == "B" and result.Deferred.A == "claimed" and result.Checkpoint == nil
        and result.Coverage.Stale == 1 and result.Coverage.Scheduled == 0 and result.Coverage.PickedUp == 0
        and result.Coverage.UnknownScheduled == 3 and result.Coverage.Met == nil) then return false end
    f.review.Batch[2] = {Assignment = "B", BatchId = "S7/batch-1", Inputs = {B = t.other},
                         ScheduledPin = t.other, PickupPin = t.failure}
    if f.turn().Coverage.PickedUp ~= 1 then return false end
    f.review.BatchId = "S7/batch-2"
    local stale = f.turn().Coverage
    return stale.Stale == 1 and stale.PickedUp == 0 and stale.UnknownPickup == 3 and stale.Percent == nil
end
