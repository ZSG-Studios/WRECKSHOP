function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local counts = abi.verify(ctx, abi.guests(ctx, path.join(work_dir, "good")))
    local spec = abi.worker_fixture(ctx, work_dir)
    local blocks = abi.read_workers(ctx, spec)
    assert(abi.units(ctx, blocks))
    assert(blocks.cli.worker.path == spec.worker.path and blocks.cli.worker.sha256 == spec.worker.sha256 and
           blocks.cli.worker.path ~= blocks.cli.executable and blocks.cli.worker.path ~= blocks.wreckshop_worker.executable,
           "CLI evidence must identify the normal worker image")
    local owned = abi.coverage(ctx, blocks, spec.inventory)
    assert(owned == 35 and counts.guests == 9 and counts.executed + owned == 494 and counts.passed == counts.executed,
           "incomplete ABI fixture matrix")
    for key, reason in pairs({
        swap = "ABI child differs for movement-c addon",
        stale = "child run differs for movement-c",
        time = "Unbound ABI start or worker for movement-c",
        start = "ABI worker did not complete movement-c",
        bytes = "Missing or changed ABI producer bytes for movement-c",
        log = "Changed ABI guest log for c",
        repeated = "duplicate case movement-c"
    }) do
        local changed = abi.guests(ctx, path.join(work_dir, key), {[key] = true})
        abi.refuses(function() abi.verify(ctx, changed) end, reason)
    end
    return true
end
