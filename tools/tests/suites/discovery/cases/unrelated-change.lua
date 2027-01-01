function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir, before, watched = evidence.guests(ctx, work_dir)
    for _, name in ipairs({"README.md", "sdk/languages/csharp/Tick.cs"}) do
        local file = path.join(dir, name)
        f.write(file, io.readfile(file) .. "changed")
    end
    local inventory = f.load(ctx)
    local original = evidence.record(inventory, "movement-rust")
    f.find(inventory.Packages, "movement-c").Version = "9.9.9"
    assert(evidence.record(inventory, "movement-rust") == original)
    table.insert(f.find(inventory.Suites, "worker-abi").Cases, "V17")
    assert(evidence.record(inventory, "movement-rust") ~= original)
    return f.expect(evidence.states(ctx, dir, before, watched), {"addons/c/movement: current", "addons/rust/movement: current", "experiences: current"})
end
