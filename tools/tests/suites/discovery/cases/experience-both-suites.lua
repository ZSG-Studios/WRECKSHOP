function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"addons", "experiences"})
    f.expect(inv.packages(dir, inventory), {})
    f.find(inventory.Experiences, "movement").Suite = "movement-live"
    f.write(path.join(dir, "experiences/movement/tests/validation.toml"), 'suite = "movement-live"\n')
    return f.expect(inv.packages(dir, inventory), {"inventory: experience movement needs exactly one of Suite or SuitePending"})
end
