function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"addons", "experiences"})
    f.expect(inv.packages(dir, inventory), {})
    f.find(inventory.Experiences, "blank").State = "pending"
    return f.expect(inv.packages(dir, inventory), {"inventory: unexpected experience blank at experiences/blank"})
end
