function run(ctx)
    assert(ctx.name == "launch-fixtures", "Expected the offline launch-fixtures suite")
    local opts = {rootdir = ctx.root, anonymous = true}
    local suite = import("tools.pipeline.domains.launch.suite", opts)
    local fixtures = import("tools.pipeline.domains.launch.fixtures", opts)
    fixtures.inventory(ctx)
    return suite.run(ctx, 8, function(ctx, row, spec, case_dir)
        return fixtures.check(ctx, row, spec, case_dir)
    end)
end
