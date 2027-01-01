-- Dedicated offline behavior unit; synthetic controls never supply live proof.
function check(ctx,row,spec,case_dir)
    assert(row.id=="barrier-evidence" and spec.id==row.id,"Barrier unit identity differs")
    return import("tools.pipeline.domains.daybreak.barrier_evidence_cases",{rootdir=ctx.root,anonymous=true}).check(ctx,spec)
end
