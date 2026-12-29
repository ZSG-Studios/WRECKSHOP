function run(t)
    local f = t.fixture("turn_fixtures")
    f.save()
    f.review.Released = {"S7-Z8/attempt-2/release"}
    f.review.ReservedPaths = t.api.array()
    local result = f.turn()
    if not (result.Plan.ByOwner.one == "A" and result.Plan.ByOwner.two == "B") then return false end

    -- A missing decision holds only A. The independently reviewed exception for B still applies.
    f.a.Parallel = nil
    f.review.Batch = {{Assignment = "A"}, {Assignment = "B"}}
    local partial = f.turn()
    local coverage = partial.Coverage
    if not (partial.Deferred.A == "parallel-required" and partial.Plan.ByOwner.two == "B"
        and #t.api.sorted_keys(partial.Plan.ByOwner) == 1 and #t.api.sorted_keys(partial.Plan.ByHelper) == 0
        and #partial.Plan.Unmatched == 0 and partial.Checkpoint == nil
        and coverage.Total == 2 and coverage.Split == 0 and coverage.Exceptions == 1
        and coverage.Unassessed == 1 and coverage.UnknownRows == 1 and coverage.Proposed == 1
        and not coverage.Complete and partial.Unidentified.A == "parallel-required") then return false end
    f.a.WritePaths = {"SRC\\B.RS"}
    local overlap = f.turn()
    if not (overlap.Deferred.A == "parallel-required" and overlap.Deferred.B == "reserved"
        and overlap.Coverage.Proposed == 0) then return false end

    -- A depends on a release from B. Its missing decision cannot freeze B's
    -- input until that release, even if A is listed first in the same turn.
    f.previous = overlap.Checkpoint
    f.a.Requires = {"B/attempt-1/release"}
    local predecessor = f.turn()
    if predecessor.Deferred.A ~= "parallel-required" or predecessor.Plan.ByOwner.two ~= "B" then return false end
    f.review.ReservedPaths = {"src/b.rs"}
    if f.turn().Deferred.B ~= "reserved" then return false end
    f.review.ReservedPaths = t.api.array()
    f.review.Claims = {{Id = "A", Owner = "one", Helper = false, WritePaths = {"src/b.rs"}}}
    local claimed = f.turn()
    return claimed.Deferred.A == "claimed" and claimed.Deferred.B == "reserved"
end
