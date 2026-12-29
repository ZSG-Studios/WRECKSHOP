function run(t)
    local f = t.fixture("turn_fixtures")
    f.limited()
    f.save()
    f.review.HelperSlots = {one = 1}
    f.review.FreeHelpers = 1
    local result = f.turn()
    if not (result.Deferred.A == "claimed" and #t.api.sorted_keys(result.Plan.ByOwner) == 0
        and #t.api.sorted_keys(result.Plan.ByHelper) == 1 and #result.Plan.ByHelper.one == 1
        and result.Plan.ByHelper.one[1] == "C" and #result.Plan.Unmatched == 0
        and result.Checkpoint == nil) then return false end

    local function blocked(turn)
        return turn.Deferred.A == "claimed" and #t.api.sorted_keys(turn.Plan.ByOwner) == 0
            and #t.api.sorted_keys(turn.Plan.ByHelper) == 0 and #turn.Plan.Unmatched == 1
            and turn.Plan.Unmatched[1] == "C" and turn.Checkpoint.Settled == true
    end
    -- Explicit unavailability overrides supervision even with a slot left.
    f.review.UnavailableOwners = {"two", "ONE"}
    if not blocked(f.turn()) then return false end
    -- A stale free-owner entry cannot undo A's claim or authorize supervision.
    f.review.UnavailableOwners = {"two"}
    f.review.HelperOnlyParents = t.api.array()
    f.review.AvailableOwners = {"one", "three"}
    if not blocked(f.turn()) then return false end

    -- The same parent can take A and supervise C together when its primary seat is free.
    local split = t.fixture("turn_fixtures")
    split.split()
    local offer = split.turn()
    local plan, coverage = offer.Plan, offer.Coverage
    if not (plan.ByOwner.one == "A" and #plan.ByHelper.one == 1 and plan.ByHelper.one[1] == "C"
        and #plan.Unmatched == 0 and offer.Checkpoint == nil and #split.review.Claims == 0
        and coverage.Total == 1 and coverage.Split == 1 and coverage.Exceptions == 0
        and coverage.Held == 0 and coverage.Proposed == 1 and coverage.ProposedRows == 2
        and coverage.Scheduled == 0 and coverage.PickedUp == 0 and coverage.Percent == nil
        and offer.Assignments.ac.Parent == "one" and #offer.Assignments.ac.Rows == 2) then return false end
    -- One unrelated row can have the same work ID as this group's original ID.
    split.b.Id, split.b.Parallel = "AC", nil
    split.review.Work[3] = split.b
    local isolated = split.turn()
    if not (isolated.Deferred.AC == "parallel-required" and isolated.Plan.ByOwner.one == "A"
        and isolated.Plan.ByHelper.one[1] == "C" and isolated.Coverage.UnknownRows == 1) then return false end
    split.review.Work = {split.a, split.c}
    split.review.Claims = {split.claim_a, split.claim_c}
    split.review.FreeHelpers, split.review.HelperSlots = 0, {}
    split.review.BatchId = "S7/batch-1"
    split.review.Batch = {{Assignment = "AC", BatchId = "S7/batch-1", Inputs = {A = t.scope, C = t.other},
                           ScheduledPin = t.receipt, PickupPin = t.other}}
    local confirmed = split.turn().Coverage
    if not (confirmed.Total == 1 and confirmed.Scheduled == 1 and confirmed.PickedUp == 1
        and confirmed.Proposed == 0 and confirmed.Percent == 100 and confirmed.Met == true) then return false end
    split.review.Batch[1].Inputs.C = nil
    local incomplete = split.turn().Coverage
    return incomplete.Stale == 1 and incomplete.Met == nil and incomplete.PickedUp == 0
end
