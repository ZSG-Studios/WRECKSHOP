function check(ctx,row,spec,case_dir)
    assert(row.id=="contact-review","Wrong contact review unit selector")
    assert(spec.source=="tools/pipeline/domains/gameplay/contact/review_cases.lua","Wrong contact review unit source")
    return import("tools.pipeline.domains.gameplay.contact.review_cases",{rootdir=ctx.root,anonymous=true})
        .check(ctx,spec,case_dir)
end
