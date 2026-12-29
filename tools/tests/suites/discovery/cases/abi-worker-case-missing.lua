function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local spec = abi.worker_fixture(ctx, work_dir)
    local blocks = abi.read_workers(ctx, spec)
    local gone = "check::faults::c6_a_looping_load_ends_on_its_own_budget"
    for _, names in ipairs({blocks.wreckshop_worker.names, spec.inventory.UnitTests.wreckshop_worker}) do
        local count = #names
        for i, name in ipairs(names) do if name == gone then table.remove(names, i); break end end
        assert(#names == count - 1, "worker fixture edit did not match")
    end
    return abi.refuses(function() abi.coverage(ctx, blocks, spec.inventory) end, "Missing ABI worker case C6")
end
