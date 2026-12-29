-- The native tests remain Python modules so Blender runs the real operator.
function run(ctx)
    local foundry = import("foundry", {
        rootdir = path.join(ctx.root, "tools", "pipeline", "domains", "rendering"),
        anonymous = true
    })
    return foundry.run(ctx)
end
