function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    sample.extra(spec, "test tests::sneaky ... ignored", true)
    local receipt = launch.require_failure(spec, "results: ignored case wreckshop_worker: tests::sneaky")
    assert(receipt.skipped[1].reason == "missing: Cargo printed no reason", "ignored case lost its reason")
    return true
end
