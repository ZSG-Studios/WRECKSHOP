function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    local current_sources = {
        ["zero-array-snapshot-at-finish"] = "run.lua",
    }
    return runner.run(ctx, "gameplay-trial-terminal", "trial", 16, current_sources)
end
