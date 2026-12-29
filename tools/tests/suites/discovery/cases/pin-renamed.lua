function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local meta = import("domains.verification.discovery.metadata", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"tools/pipeline/backends/windows/packages.json", "tools/pipeline/backends/windows/rust.json"})
    f.expect(meta.pins(dir, inventory), {})
    local packages = path.join(dir, "tools/pipeline/backends/windows/packages.json")
    f.replace(packages, '"zig"', '"zigg"')
    f.replace(path.join(dir, "tools/pipeline/backends/windows/rust.json"), '"rustfmt"', '"clippy"')
    return f.expect(meta.pins(dir, inventory), {
        "inventory: missing pin zig in tools/pipeline/backends/windows/packages.json",
        "inventory: unexpected pin zigg in tools/pipeline/backends/windows/packages.json",
        "inventory: missing pin rustfmt in tools/pipeline/backends/windows/rust.json",
        "inventory: unexpected pin clippy in tools/pipeline/backends/windows/rust.json"
    })
end
