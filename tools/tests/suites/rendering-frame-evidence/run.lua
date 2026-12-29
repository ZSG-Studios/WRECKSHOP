function run(ctx)
    assert(ctx.name == "rendering-frame-evidence", "Wrong rendering coordinator")
    local renderer = import("runner", {rootdir = path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous = true})
    return renderer.run(ctx)
end
