function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    sample.extra(spec, "test tests::boom - should panic ... ok")
    launch.require_failure(spec, "results: unexpected case wreckshop_worker: tests::boom")
    return true
end
