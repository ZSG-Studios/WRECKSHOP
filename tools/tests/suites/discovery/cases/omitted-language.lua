function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"addons", "experiences"})
    f.expect(inv.packages(dir, inventory), {})
    os.rm(path.join(dir, "addons/zig/movement"))
    local remaining = {}
    for _, item in ipairs(inventory.Packages) do
        if item.Id ~= "movement-zig" then table.insert(remaining, item) end
    end
    local reason = {"inventory: expected one current movement package for zig"}
    f.expect(inv.movement(remaining, {}), reason)
    f.expect(inv.movement(remaining, {"rust", "zig"}), reason)
    f.expect(inv.movement(remaining, {"rust"}), {})
    return f.expect(inv.packages(dir, inventory), {"inventory: missing package movement-zig at addons/zig/movement"})
end
