function run(ctx)
    local domain = import("tools.pipeline.domains.build.target", {rootdir = ctx.root, anonymous = true})
    return domain.run(ctx)
end
