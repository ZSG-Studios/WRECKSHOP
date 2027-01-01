function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    return runner.run(ctx, "gameplay-contact-presenter", "contact", 82, {
        ["presenter-wrong-body"] = "cases/presenter-wrong-body.json"
    })
end
