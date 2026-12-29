function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    f.write(path.join(work_dir, "source.txt"), "input")
    spec.paths = {"source.txt"}
    sample.extra(spec, "test tests::sneaky ... ignored", true)
    local receipt = launch.require_failure(spec, "ignored case wreckshop_worker: tests::sneaky")
    return f.expect(evidence.stale(work_dir), {"workspace/test/" .. receipt.run .. " current, receipt result fail"})
end
