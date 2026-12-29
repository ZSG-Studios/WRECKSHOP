function run(ctx)
    for _ in pairs(ctx.inputs or {}) do raise("launch-graph uses only its frozen fixtures.") end
    local options = {rootdir = ctx.root, anonymous = true}
    local suite = import("tools.pipeline.domains.launch.suite", options)
    local cases = import("tools.pipeline.domains.launch.graph_cases", options)
    return suite.run(ctx, 14, function(ctx, row, spec, case_dir)
        return cases.check(ctx, row, spec, case_dir)
    end)
end
