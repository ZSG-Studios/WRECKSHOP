function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local spec = abi.worker_fixture(ctx, work_dir)
    local blocks = abi.read_workers(ctx, spec)
    local cases = f.find(spec.inventory.Suites, "worker-abi").Cases
    assert(table.remove(cases) == "K1", "missing K1 fixture")
    return abi.refuses(function() abi.coverage(ctx, blocks, spec.inventory) end, "unexpected case K1")
end
