function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir, settings = evidence.init(work_dir)
    local clean = evidence.diff(dir, settings)
    local name = path.join(dir, "café.txt")
    f.write(name, "one")
    local first = evidence.diff(dir, settings)
    f.write(name, "two")
    local second = evidence.diff(dir, settings)
    assert(clean ~= first and first ~= second, "untracked Unicode path was ignored")
    return true
end
