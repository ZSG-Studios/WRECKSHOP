function run(ctx)
    return import("tools.pipeline.domains.build.cache", {rootdir=ctx.root, anonymous=true}).verify(ctx)
end
