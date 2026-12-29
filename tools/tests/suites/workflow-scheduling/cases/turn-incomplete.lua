function run(t)
    local f = t.fixture("turn_fixtures")
    f.review.ReservedPaths = nil
    if not f.held() then return false end
    f.review.ReservedPaths = {}
    if not f.held() then return false end
    f.review.ReservedPaths = t.api.array()
    f.review.Completed = t.api.array()
    if not f.held() then return false end
    f.review.Completed = {}
    f.review.Claims = f.null
    if not f.held() then return false end

    local split = t.fixture("turn_fixtures")
    split.split()
    split.review.Work = {split.a}
    if split.turn().Deferred.A ~= "parallel-required" then return false end
    split.a.Parallel = {Assignment = "AC", Parent = "one", Mode = "atomic", Reason = "Single writer"}
    if split.turn().Deferred.A ~= "parallel-invalid" then return false end
    split.a.Parallel.Recheck, split.a.Parallel.Reason = "writer-release", " "
    if split.turn().Deferred.A ~= "parallel-invalid" then return false end
    split.a.Parallel = split.null
    return split.turn().Deferred.A == "parallel-invalid"
end
