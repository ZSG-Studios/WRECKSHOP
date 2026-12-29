function run(ctx)
    local trial = import("tools.pipeline.domains.launch.trial_rust", {rootdir = ctx.root, anonymous = true})
    return trial.run(ctx)
end
