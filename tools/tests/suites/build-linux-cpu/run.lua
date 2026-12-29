function run(ctx)
    return import("tools.pipeline.domains.build.cpu", {rootdir=ctx.root, anonymous=true}).verify(ctx)
end
