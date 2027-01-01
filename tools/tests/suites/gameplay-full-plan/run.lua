function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    return runner.run(ctx, "gameplay-full-plan", "plan", 71, {
        ["foreign-full-application-header"] = "viewer_settings.lua"
    })
end
