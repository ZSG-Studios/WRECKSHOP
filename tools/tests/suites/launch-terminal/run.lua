function run(ctx)
    local opts = {rootdir=ctx.root,anonymous=true}
    local maps = import("tools.pipeline.domains.launch.maps",opts)
    assert(ctx.name == "launch-terminal" and maps.empty(ctx.inputs), "launch-terminal takes no external inputs")
    local suite = import("tools.pipeline.domains.launch.suite",opts)
    local checks = import("tools.pipeline.domains.launch.terminal_checks",opts)
    return suite.run(ctx,9,checks.check)
end
