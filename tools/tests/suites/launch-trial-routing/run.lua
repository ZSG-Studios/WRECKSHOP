function run(ctx)
    local modules = {rootdir=ctx.root,anonymous=true}
    local maps = import("tools.pipeline.domains.launch.maps",modules)
    assert(ctx.name == "launch-trial-routing" and maps.empty(ctx.inputs), "Unexpected trial fixture inputs")
    local suite = import("tools.pipeline.domains.launch.suite",modules)
    local trial = import("tools.pipeline.domains.launch.trial_routing",modules)
    local data = import("tools.pipeline.core.data",modules)
    local manifest = import("tools.pipeline.core.registry",modules).read(ctx.suite_dir)
    local expected
    for _, group in ipairs(data.read(path.join(ctx.root,"tools/tests/expected.json")).Suites) do
        if group.Id == "live-trial-routing-fixture" then
            assert(not expected and group.State == "current" and group.Runner == "script", "Changed trial routing group")
            expected = group.Cases
        end
    end
    assert(data.is_array(expected) and #expected == 14, "Incomplete trial routing inventory")
    for i, id in ipairs(expected) do
        assert(manifest.cases[i] and manifest.cases[i].id == id, "Trial routing identity differs at " .. id)
    end
    return suite.run(ctx, 14, trial.check)
end
