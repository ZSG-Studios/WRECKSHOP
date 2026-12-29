function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local cargo = import("domains.verification.discovery.cargo", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = abi.worker_fixture(ctx, work_dir)
    -- Leave both test harnesses intact when testing a missing or repeated
    -- normal worker. Keep each refusal's streams and receipt separately.
    for _, copies in ipairs({0, 2}) do
        local changed = abi.worker_fixture(ctx, path.join(work_dir, "cli-images-" .. copies))
        local stream, image = changed.saved.stdout, changed.worker.record .. "\n"
        local first, last = stream:find(image, 1, true)
        assert(first and not stream:find(image, last + 1, true), "Expected one CLI worker artifact")
        changed.saved.stdout = stream:sub(1, first - 1) .. image:rep(copies) .. stream:sub(last + 1)
        abi.refuses(function() abi.read_workers(ctx, changed) end,
                    copies == 0 and "Missing normal wreckshop-worker executable for CLI evidence" or
                                    "Missing, duplicate or displaced CLI worker")
    end
    local json = import("core.base.json", {anonymous=true})
    local wrong = abi.worker_fixture(ctx, path.join(work_dir, "cli-image-displaced"))
    local message = json.decode(wrong.worker.record)
    message.executable = wrong.worker.path .. ".copy"
    f.copy(wrong.worker.path, message.executable)
    local first, last = wrong.saved.stdout:find(wrong.worker.record, 1, true)
    assert(first, "Expected a CLI worker record to displace")
    wrong.saved.stdout = wrong.saved.stdout:sub(1, first - 1) .. json.encode(message) .. wrong.saved.stdout:sub(last + 1)
    abi.refuses(function() abi.read_workers(ctx, wrong) end, "Missing, duplicate or displaced CLI worker")
    local fixture = sample.create(ctx, work_dir)
    local expected = {}
    for _, key in ipairs({"foreign_before", "foreign_between", "foreign_after"}) do
        fixture.blocks[key] = sample.block(key, {"c6_lent"})
        table.insert(expected, "results: unexpected case " .. key .. ": c6_lent")
    end
    spec.saved.stderr = spec.saved.stderr:gsub("^[^\n]+\n", "")
    abi.refuses(function() abi.read_workers(ctx, spec) end, "Expected worker and cli Cargo harnesses")
    fixture.worker_order = {"foreign_before","foreign_between","cli","foreign_after"}
    local result = cargo.worker(fixture.inventory, sample.execute(fixture))
    for key in pairs(result.covered) do raise("unexpected worker case evidence %s", key) end
    for _, name in ipairs(fixture.inventory.UnitTests.wreckshop_worker) do
        table.insert(expected, "results: missing case wreckshop_worker: " .. name)
    end
    return f.expect(result.problems, expected)
end
