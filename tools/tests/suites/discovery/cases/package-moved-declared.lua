function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"addons", "experiences"})
    f.expect(inv.packages(dir, inventory), {})
    os.mv(path.join(dir, "addons/rust/movement"), path.join(dir, "addons/rust/walk"))
    f.find(inventory.Packages, "movement-rust").Path = "addons/rust/walk"
    return f.expect(inv.packages(dir, inventory), {})
end
