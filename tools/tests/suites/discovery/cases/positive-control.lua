function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local meta = import("domains.verification.discovery.metadata", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = meta.workspace(ctx, work_dir)
    for _, file in ipairs({"addons", "experiences", "xmake.lua", "tools/pipeline/core/commands.lua", "markdowns/plan/delivery.md",
                           "tools/pipeline/backends/windows/rust.json", "tools/pipeline/backends/windows/packages.json"}) do
        f.copy(path.join(ctx.root, file), path.join(dir, file))
    end
    f.expect(inv.packages(dir, inventory), {})
    f.expect(inv.qualification(dir, inventory), {})
    f.expect(meta.pins(dir, inventory), {})
    f.expect(meta.commands(dir, inventory), {})
    return f.expect(meta.members(ctx, dir, inventory), {})
end
