-- Real published helper only. No session, game, issuer or simulated terminal.
function check(ctx,row,spec,work)
    assert(row.id=="private-helper-directory-original" and spec.id==row.id and
        spec.kind=="native-private-helper-directory" and ctx.name=="launch-entry" and ctx.offline==true and
        ctx.host=="windows" and ctx.target=="windows" and ctx.host_arch=="x86_64" and
        ctx.target_arch=="x86_64" and not ctx.slot and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
        "original Windows directory fixture required")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local build=import("tools.pipeline.core.build",opt)
    local job=table.copy(ctx)
    job.work_dir,job.launch_record,job.daybreak_directory_fixture=work,{processes=data.array()},true
    local e=build.env(job)
    local server=path.join(ctx.root,".data/build/live/server/wreckshop.exe")
    -- The one-use operator independently pins actual publication inputs.
    -- Durable source checks current receipt/source/helper consistency through
    -- Build's production contract; this receipt does not grant operator approval.
    local receipt_file=server..".build.json"
    local receipt_sha=e.files.file_hash(receipt_file)
    local published=data.read(receipt_file)
    assert(published.role=="server" and published.trial==false and type(published.privateHelper)=="table",
        "ordinary server publication required")
    local helper=published.privateHelper.sha256
    assert(type(helper)=="string" and #helper==64 and helper:match("^[A-F0-9]+$"),
        "published helper identity unavailable")
    local selected=build.private_role(job,e,server,helper)
    assert(selected.receiptSha256==receipt_sha and e.files.file_hash(receipt_file)==receipt_sha and
        e.files.file_hash(server)==published.program,"original role publication changed")
    local expected={image=published.program,receipt=receipt_sha}
    local owner,result
    local ok=pcall(function()
        owner=import("tools.pipeline.domains.daybreak.connection",opt).open(
            job,e,server,helper,os.mclock()+60000,expected)
        result=owner.directory_original_fixture()
    end)
    -- Keep exact fixed production evidence on all paths, including failed acquisition.
    local cleaned=false
    if owner then
        local released,value=pcall(owner.release)
        cleaned=released and value==true
    end
    -- Cleanup may finish after cancellation: observe it before any pass artifact.
    -- An unavailable/throwing cancellation callback is not permission to pass.
    local cancellationRead,cancelled=pcall(ctx.cancelled)
    local active=cancellationRead and cancelled==false
    data.write(path.join(work,"private-helper-observation.json"),{
        schemaVersion=1,result=ok and cleaned and active and "pass" or "fail",
        cancellation=active and "clear" or cancellationRead and cancelled==true and "observed" or "unavailable",
        cleanup=cleaned and "complete" or "unconfirmed",observation=job.launch_record})
    assert(ok and cleaned,"original directory fixture failed; fixed evidence retained")
    assert(active,"original directory fixture cancelled or cancellation unavailable; fixed evidence retained")
    assert(ctx.cancelled()==false,"original directory fixture cancelled")
    return {result="pass",genuineDirectory=result.positive,existingTargetRefused=result.existingTargetRefused,
        originalTerminalsAndDrains=result.originalTerminalsAndDrains,cleanupComplete=true,helperSha256=helper}
end
