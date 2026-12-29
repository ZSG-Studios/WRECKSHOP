function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local meta = import("domains.verification.discovery.metadata", {rootdir = base, anonymous = true})
    local inventory = f.load(ctx)
    local dir = f.checkout(ctx, work_dir, {"xmake.lua", "tools/pipeline/core/commands.lua"})
    f.expect(meta.commands(dir, inventory), {})
    f.replace(path.join(dir, "xmake.lua"), "role-graph, live-session,", "role-graph,")
    f.replace(path.join(dir, "tools/pipeline/core/commands.lua"), '["role-graph"]={}', '["wrong-role"]={}')
    return f.expect(meta.commands(dir, inventory), {
        "inventory: mismatch xmake.lua: commands", "inventory: mismatch tools/pipeline/core/commands.lua: commands"
    })
end
