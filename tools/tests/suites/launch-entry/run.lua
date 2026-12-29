function run(ctx)
    local opts = {rootdir=ctx.root,anonymous=true}
    local maps = import("tools.pipeline.domains.launch.maps",opts)
    assert(ctx.name == "launch-entry" and maps.empty(ctx.inputs), "launch-entry takes no external inputs")
    local suite = import("tools.pipeline.domains.launch.suite",opts)
    local checks = import("tools.pipeline.domains.launch.entry_checks",opts)
    return suite.run(ctx,6,checks.check)
end
