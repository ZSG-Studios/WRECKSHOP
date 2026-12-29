function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local cargo = import("domains.verification.discovery.cargo", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    local files = {"engine/wasmtime/crates/wasmtime/src/lib.rs", ".cargo/config.toml", "tools/pipeline/core/runner.lua",
                   "tools/pipeline/domains/verification/discovery/cargo.lua", "tools/addons/dotnet/pack/src/main.rs"}
    for i, name in ipairs(files) do
        if i == 1 then f.write(path.join(work_dir, name), "// stand-in\n")
        else f.copy(path.join(ctx.root, name), path.join(work_dir, name)) end
    end
    spec.paths = {"engine", ".cargo", "tools"}
    local receipt = launch.require_pass(spec)
    local label = "workspace/test/" .. receipt.run .. " "
    f.expect(evidence.stale(work_dir), {label .. "current"})
    for i, name in ipairs(files) do
        local file = path.join(work_dir, name)
        local original = io.readfile(file, {encoding="binary"})
        f.write(file, original .. "\n# changed")
        f.expect(evidence.stale(work_dir), {label .. "stale: " .. (i == 1 and "engine" or name)})
        f.write(file, original)
    end
    return f.expect(evidence.stale(work_dir), {label .. "current"})
end
