function run(ctx)
    local domain = import("tools.pipeline.domains.build.pack", {rootdir = ctx.root, anonymous = true})
    return domain.run(ctx)
end
