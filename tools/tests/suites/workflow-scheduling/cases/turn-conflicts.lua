function run(t)
    local f = t.fixture("turn_fixtures")
    f.contested()
    local result = f.turn()
    if not (result.Deferred.D == "reserved" and result.Deferred.E == "overlap"
        and result.Deferred.F == "overlap" and result.Plan.ByOwner.three == "G") then return false end

    -- Different deliverable names do not make two writers on the same file independent.
    local split = t.fixture("turn_fixtures")
    split.split()
    split.c.WritePaths = {"SRC\\A.RS"}
    local conflict = split.turn()
    if not (conflict.Deferred.A == "parallel-invalid" and conflict.Deferred.C == "parallel-invalid"
        and #t.api.sorted_keys(conflict.Plan.ByOwner) == 0 and #t.api.sorted_keys(conflict.Plan.ByHelper) == 0
        and conflict.Coverage.Held == 1 and conflict.Coverage.Proposed == 0) then return false end
    split.c.WritePaths = {"src/c.rs"}
    local part = split.c.Parallel
    part.Parent = "three"
    if split.turn().Deferred.A ~= "parallel-invalid" then return false end
    part.Parent, part.Deliverable = "one", split.a.Parallel.Deliverable:upper()
    if split.turn().Deferred.C ~= "parallel-invalid" then return false end
    split.split()
    split.a.Parallel.Parent, split.c.Parallel.Parent = "unqualified", "unqualified"
    return split.turn().Deferred.A == "parallel-invalid"
end
