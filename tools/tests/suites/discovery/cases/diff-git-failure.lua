function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir, settings = evidence.init(work_dir)
    evidence.diff(dir, settings)
    os.mv(path.join(dir, ".git"), path.join(dir, "original.git"))
    f.write(path.join(dir, ".git"), "gitdir: nowhere")
    local refused = false
    try {function() evidence.diff(dir, settings) end, catch {function() refused = true end}}
    assert(refused, "a failing Git was counted as a clean tree")
    return true
end
