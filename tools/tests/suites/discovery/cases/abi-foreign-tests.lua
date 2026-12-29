function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local cargo = import("domains.verification.discovery.cargo", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = abi.worker_fixture(ctx, work_dir)
    local fixture = sample.create(ctx, work_dir)
    local expected = {}
    for _, key in ipairs({"foreign_before", "foreign_between", "foreign_after"}) do
        fixture.blocks[key] = sample.block(key, {"c6_lent"})
        table.insert(expected, "results: unexpected case " .. key .. ": c6_lent")
    end
    spec.saved.stderr = "Running unittests src/main.rs (foreign_before-0123456789abcdef" .. spec.env.exe_suffix .. ")\n" .. spec.saved.stderr
    abi.refuses(function() abi.read_workers(ctx, spec) end, "Foreign ABI harness")
    fixture.worker_order = {"foreign_before","wreckshop_worker","foreign_between","cli","foreign_after"}
    f.expect(cargo.worker(fixture.inventory, sample.execute(fixture)).problems, expected)
    local gone = "check::faults::c6_a_looping_load_ends_on_its_own_budget"
    sample.remove(fixture, gone)
    sample.extra(fixture, "test tests::other ... ok")
    local changed = cargo.worker(fixture.inventory, sample.execute(fixture))
    assert(not changed.covered.C6, "a foreign binary supplied C6")
    table.insert(expected, "results: unexpected case wreckshop_worker: tests::other")
    return f.expect(changed.problems, expected)
end
