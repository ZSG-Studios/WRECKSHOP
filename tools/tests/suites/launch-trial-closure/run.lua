function run(ctx)
    local modules = {rootdir = ctx.root, anonymous = true}
    local maps = import("tools.pipeline.domains.launch.maps", modules)
    assert(ctx.name == "launch-trial-closure" and maps.empty(ctx.inputs), "Unexpected trial fixture inputs")
    local suite = import("tools.pipeline.domains.launch.suite", modules)
    local trial = import("tools.pipeline.domains.launch.trial_closure", modules)
    return suite.run(ctx, 29, trial.check)
end
