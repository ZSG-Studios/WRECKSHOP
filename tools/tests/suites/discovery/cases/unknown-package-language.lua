function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"addons", "experiences"})
    f.expect(inv.packages(dir, inventory), {})
    f.find(inventory.Packages, "movement-zig").Language = "zog"
    f.replace(path.join(dir, "addons/zig/movement/addon.toml"), 'language = "zig"', 'language = "zog"')
    return f.expect(inv.packages(dir, inventory), {"inventory: unknown language zog for package movement-zig"})
end
