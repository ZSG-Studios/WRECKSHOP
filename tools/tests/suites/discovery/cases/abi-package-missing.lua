function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local cargo = import("domains.verification.discovery.cargo", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = abi.worker_fixture(ctx, work_dir)
    table.remove(spec.saved.argv, 6)
    table.remove(spec.saved.argv, 5)
    abi.refuses(function() abi.read_workers(ctx, spec) end, "Wrong ABI Cargo arguments")
    local fixture = sample.create(ctx, work_dir)
    local text, status = sample.execute(fixture)({"test","--locked","--offline"})
    local result = cargo.verdict(text, cargo.names(fixture.inventory, ctx.host, true), {}, status)
    local expected = {}
    for binary, names in pairs(cargo.names(fixture.inventory, ctx.host, false)) do
        if binary ~= "wreckshop_worker" and binary ~= "cli" then
            for _, name in ipairs(names) do table.insert(expected, "results: unexpected case " .. binary .. ": " .. name) end
        end
    end
    return f.expect(result.problems, expected)
end
