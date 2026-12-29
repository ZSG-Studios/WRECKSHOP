function run(ctx)
    assert(ctx.name == "build-consumers", "wrong suite")
    return import("tools.pipeline.domains.build.consumers_bridge", {rootdir=ctx.root}).checks(ctx)
end
