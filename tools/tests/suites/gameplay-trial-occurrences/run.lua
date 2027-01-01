function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    local current_sources = {
        ["zero-validates-raw-arrival-actions"] = "run.lua",
        ["impaired-validates-raw-arrival-actions"] = "run.lua",
        ["impaired-retry-before-original"] = "run.lua",
    }
    return runner.run(ctx, "gameplay-trial-occurrences", "trial", 13, current_sources)
end
