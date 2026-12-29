function run(t)
    local f = t.fixture("turn_fixtures")
    f.save()
    f.review.Released = {"S7-Z8/attempt-2/release"}
    local result = f.turn()
    if not (result.Plan.ByOwner.two == "B" and result.Deferred.A == "reserved"
        and result.Checkpoint == nil) then return false end

    -- An exception expires at its named event even when the queue is identical.
    local decision = f.b.Parallel
    decision.Mode, decision.Recheck = "serial", f.b.Requires[1]
    local expired = f.turn()
    if expired.Deferred.B ~= "parallel-recheck" or expired.Coverage.Held ~= 1
        or not expired.Checkpoint.Settled then return false end
    f.review.Events = nil
    local released = f.turn()
    if released.Deferred.B ~= "parallel-recheck" or released.Rechecks.b ~= decision.Recheck then return false end
    f.review.Events = t.api.array()
    f.previous = expired.Checkpoint
    decision.Recheck = "S7-B/next-review"
    local revised = f.turn()
    if revised.Plan.ByOwner.two ~= "B" or revised.Assignments.b.Reason ~= decision.Reason
        or revised.Assignments.b.Recheck ~= decision.Recheck then return false end
    f.review.Events = {decision.Recheck}
    local changed = f.turn()
    if changed.Deferred.B ~= "parallel-recheck" or not changed.Checkpoint.Settled
        or changed.Coverage.Proposed ~= 0 or changed.Rechecks.b ~= decision.Recheck then return false end
    f.previous = changed.Checkpoint
    f.review.Events = t.api.array()
    local stale = f.turn()
    if stale.Deferred.B ~= "parallel-recheck" or stale.Plan ~= nil then return false end
    -- Replacing an expired exception must not erase its earlier trigger
    -- or turn an old release into present prerequisite evidence.
    f.previous = stale.Checkpoint
    f.review.Released = t.api.array()
    decision.Recheck = "S7-B/future-review"
    local blocked = f.turn()
    if blocked.Deferred.B ~= "prerequisite" or not blocked.Checkpoint then return false end
    f.previous = blocked.Checkpoint
    decision.Recheck = "S7-B/next-review"
    if f.turn().Deferred.B ~= "parallel-recheck" then return false end
    f.review.Released = {f.b.Requires[1]}
    f.previous, f.review.Events = nil, nil
    if f.turn().Deferred.B ~= "parallel-required" then return false end
    f.review.Events = {stale.Rechecks.b}
    return f.turn().Deferred.B == "parallel-recheck"
end
