function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    return runner.run(ctx, "gameplay-contact-denial", "contact", 19)
end
