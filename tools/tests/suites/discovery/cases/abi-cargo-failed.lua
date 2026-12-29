function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local cargo = import("domains.verification.discovery.cargo", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = abi.worker_fixture(ctx, work_dir)
    spec.saved.exit_code = 101
    abi.refuses(function() abi.read_workers(ctx, spec) end, "Invalid ABI Cargo evidence")
    local fixture = sample.create(ctx, work_dir)
    fixture.exit = 101
    return f.expect(cargo.worker(fixture.inventory, sample.execute(fixture)).problems, {"results: cargo test exited with code 101"})
end
