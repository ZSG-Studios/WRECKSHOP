function run(t)
    local f = t.fixture("turn_fixtures")
    f.save()
    local result = f.turn()
    if not (result.Reconcile == false and result.Plan == nil and result.Checkpoint.Settled == true) then return false end

    -- Keep queue, work IDs, input pins and capacity fixed while the parent supplies its split.
    local split = t.fixture("turn_fixtures")
    split.split()
    split.review.Batch = {{Assignment = "AC"}}
    local primary, helper = split.a.Parallel, split.c.Parallel
    split.a.Parallel, split.c.Parallel = nil, nil
    split.save()
    local quiet = split.turn()
    if quiet.Reconcile or quiet.Plan ~= nil or quiet.Checkpoint.Settled ~= true
        or quiet.Deferred.A ~= "parallel-required" or quiet.Deferred.C ~= "parallel-required"
        or quiet.Coverage.Total ~= 1 or quiet.Coverage.Unassessed ~= 1 or quiet.Coverage.UnknownRows ~= 2
        or quiet.Coverage.Complete or quiet.Coverage.Proposed ~= 0 then return false end
    split.previous = quiet.Checkpoint
    split.a.Parallel, split.c.Parallel = primary, helper
    local wake = split.turn()
    return wake.Reconcile == false and wake.Plan.ByOwner.one == "A" and #wake.Plan.ByHelper.one == 1
        and wake.Plan.ByHelper.one[1] == "C" and wake.Checkpoint == nil
        and wake.Coverage.Complete and wake.Coverage.Proposed == 1 and wake.Coverage.ProposedRows == 2
end
