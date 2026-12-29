function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local file = "markdowns/plan/delivery.md"
    local dir = f.checkout(ctx, work_dir, {file})
    f.expect(inv.qualification(dir, inventory), {})
    local plan = path.join(dir, file)
    local text = io.readfile(plan)
    local original = assert(text:match("\n(| %s*%[N0%][^\r\n]*)"), "missing N0 row")
    f.find(inventory.Checks, "N0").Lead = "Nobody"
    return f.expect(inv.qualification(dir, inventory), {"inventory: missing check N0|Tooling & Builds|0", "inventory: unexpected check N0|Nobody|0"})
end
