function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    sample.extra(spec, "test tests::same ... ok")
    table.insert(spec.inventory.UnitTests.wreckshop_worker, "tests::same")
    table.insert(spec.inventory.UnitTests.wreckshop, "tests::same")
    launch.require_failure(spec, "results: missing case wreckshop: tests::same")
    return true
end
