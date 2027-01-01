function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"addons", "experiences"})
    f.expect(inv.packages(dir, inventory), {})

    local alternate = table.copy(f.find(inventory.Experiences, "movement"))
    alternate.Id = "alternate-movement"
    -- Keep the real record last. Without a path check it would hide the collision.
    table.insert(inventory.Experiences, 1, alternate)
    return f.expect(inv.packages(dir, inventory),
                    {"inventory: duplicate record experience path experiences/movement"})
end
