function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir = f.checkout(ctx, work_dir, {"Cargo.toml", "Cargo.lock", ".cargo", "tools/tests/expected.json", "xmake.lua"})
    local manifest = "engine/wasmtime/crates/wasmtime/Cargo.toml"
    f.write(path.join(dir, manifest), '[package]\nname = "wasmtime"\n')
    local paths = {"Cargo.toml", "Cargo.lock", ".cargo", "engine", "tools", "xmake.lua"}
    local before = evidence.snapshot(dir, paths)
    assert(evidence.changed(dir, before, paths) == "current")
    for _, name in ipairs({manifest, ".cargo/config.toml", "Cargo.lock"}) do
        local file = path.join(dir, name)
        local bytes = io.readfile(file, {encoding="binary"})
        if name == manifest then os.rm(file) else f.write(file, bytes .. "\n# changed") end
        assert(evidence.changed(dir, before, paths) == "stale: " .. (name == manifest and "engine" or name), "not stale after changing " .. name)
        f.write(file, bytes)
    end
    assert(evidence.changed(dir, before, paths) == "current")
    return true
end
