function run(ctx)
    assert(ctx.name == "launch-fixtures", "Expected the offline launch-fixtures suite")
    local opts = {rootdir = ctx.root, anonymous = true}
    local suite = import("tools.pipeline.domains.launch.suite", opts)
    local fixtures = import("tools.pipeline.domains.launch.fixtures", opts)
    fixtures.inventory(ctx)
    return suite.run(ctx, 16, function(ctx, row, spec, case_dir)
        if row.id == "barrier-evidence" or row.id == "contact-review"
            or row.id == "selected-row-envelope" or row.id == "contact-host-revalidation"
            or row.id == "selected-original-acceptance" or row.id == "contact-join"
            or row.id == "selected-row-source-change" or row.id == "selected-row-producer-boundary" then
            return import("cases." .. row.id,{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row,spec,case_dir)
        end
        return fixtures.check(ctx, row, spec, case_dir)
    end)
end
