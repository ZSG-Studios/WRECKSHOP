-- Four production private operations, no role, endpoint, ticket or credential.
-- The held row measures the same operations under the native input holder.
function check(ctx,row,spec,work)
    local held_row=row.id=="private-helper-binding-cost-held"
    assert(ctx.name=="launch-entry" and (ctx.scope=="case" or ctx.scope=="suite") and ctx.offline==true and
        ctx.host=="windows" and ctx.target=="windows" and ctx.host_arch=="x86_64" and ctx.target_arch=="x86_64" and
        not ctx.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT") and
        (held_row or row.id=="private-helper-binding-cost") and spec.id==row.id and
        spec.kind=="production-private-binding-cost" and not(held_row and ctx.compact_role_publication_sha256),
        "selected original binding cost case required")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local build=import("tools.pipeline.core.build",opt)
    local process=import("tools.pipeline.domains.launch.process",opt)
    local public=import("tools.pipeline.domains.launch.public",opt)
    assert(not ctx.compact_role_publication_sha256 or ctx.scope=="case",
        "compact binding cost requires an explicit focused case")
    local job=table.copy(ctx)
    -- Narrow to this actual registered row, never impersonate another case.
    job.scope,job.cases="case",{row}
    job.work_dir,job.launch_record,job.daybreak_binding_fixture=work,{processes=data.array()},true
    local owner,result,e,hold_setup_ms,replacement_ms,window_ms,window_parts
    local step="publication"
    local ok,problem=pcall(function()
        e=process.prepare_role_hashing(job)
        local server=public.images(e).server
        local proof=server..".build.json"
        local sha=e.files.file_hash(proof)
        local receipt=data.read(proof)
        assert(receipt.role=="server" and receipt.trial==false and type(receipt.privateHelper)=="table",
            "original ordinary published server required")
        local helper=receipt.privateHelper.sha256
        local selected=build.private_role(job,e,server,helper)
        assert(selected.receiptSha256==sha and e.files.file_hash(proof)==sha and
            e.files.file_hash(server)==receipt.program,"original binding publication changed")
        step="connection"
        owner=import("tools.pipeline.domains.daybreak.connection",opt).open(
            job,e,server,helper,os.mclock()+60000,{image=receipt.program,receipt=sha})
        if held_row then
            local started=os.mclock()
            step="hold-start"
            owner.begin_start()
            step="held-verification"
            build.private_role(job,e,server,helper)
            hold_setup_ms=os.mclock()-started
            -- A second request under one hold adds the replacement comparison.
            started=os.mclock()
            step="replacement-start"
            owner.begin_start()
            step="replacement-verification"
            build.private_role(job,e,server,helper)
            replacement_ms=os.mclock()-started
        end
        step="operations"
        result=owner.binding_cost_fixture()
        -- A silently missing holder would report the unheld cost as the held one.
        if held_row then assert(owner.held_program(server)==receipt.program,"binding fixture was not held") end
        -- WS-002: the RejoinVariant replacement's request-to-confirm calls, in live
        -- order. Not covered: the four pin file hashes of the session's own verify,
        -- the ticket journal scan and a running Host.
        if held_row then
            step="window-arrange"
            local private=import("tools.pipeline.domains.build.private_files",opt)
            local stage=import("tools.pipeline.domains.launch.stage",opt)
            local images={client=public.images(e).client,server=server}
            local client_dir=path.directory(images.client)
            owner.begin_start()
            build.private_role(job,e,images.client,helper)
            local window=import("tools.pipeline.domains.daybreak.rejoin_window",opt).open(private,e,"RejoinVariant")
            -- The fixture's tracked 2064-byte reply stands for the ticket:
            -- held, then read by the private reader before the window.
            local response=path.join(job.work_dir,"connection","response.data")
            -- Control for the refusal below: unheld, the same open succeeds.
            assert(io.open(response,"ab"),"reply not writable before the hold"):close()
            window.hold({{"tree",client_dir},{"absent",path.join(client_dir,"assets")},
                {"file",server},{"file",public.images(e).worker}},
                response,function(file) owner.verify(file) end)
            local function none() end
            window.verify(none,function() return stage.package_identity(job,e,images) end)
            window.compare(function() build.private_role(job,e,images.client,helper) end)
            local script=path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/stock.json")
            step="window"
            window_parts={}
            local started=os.mclock()
            local function mark(name) window_parts[name]=os.mclock()-started end
            owner.begin_start()
            window.arm()
            build.private_role(job,e,images.client,helper)
            mark("request")
            window.verify(none,function() assert(false,"armed window ran the complete check") end)
            build.private_role(job,e,images.client,helper)
            mark("verify")
            assert(owner.held_program(images.client),"replacement client was not held")
            build.private_role(job,e,images.client,helper)
            mark("role")
            assert(window.ticket_read(response),"held reply would be read in the window")
            mark("ticket")
            hash.sha256(script)
            window.disarm()
            mark("confirm")
            window_ms=os.mclock()-started
            -- Outside the timed block. The held file refuses write and delete.
            local kept=io.readfile(response,{encoding="binary"})
            local opened,handle=pcall(io.open,response,"ab")
            assert(not opened or not handle,"held reply opened for writing")
            pcall(os.rm,response)
            assert(os.isfile(response) and io.readfile(response,{encoding="binary"})==kept,
                "held reply was written or deleted")
            -- The holder stays alive: release below ends this live hold, as after
            -- a failed window, and then removes the held reply.
            private.confirm_role_start(e)
        end
    end)
    -- Read the holder before release closes it. The error text stays in the local
    -- observation; the verdict below is unchanged.
    local failure,release_error
    if not ok then
        local start=e and e.role_start
        failure={step=step,error=tostring(problem),holder=start and
            {allSent=start.common==true,lost=start.lost==true,reason=start.holder.reason}}
    end
    local custody=owner or job.daybreak_private_custody
    local cleaned=false
    if custody then
        local released,value=pcall(custody.release);cleaned=released and value==true
        if not released then release_error=tostring(value) end
    end
    local read,cancelled=pcall(ctx.cancelled)
    -- Observations never self-certify a pass artifact, especially on late cancellation.
    data.write(path.join(work,"private-binding-observation.json"),{schemaVersion=1,result="observations-only",
        operationsCompleted=ok,failure=failure,releaseError=release_error,
        cleanup=cleaned and "complete" or "unconfirmed",
        cancellation=read and cancelled==false and "clear" or "unavailable-or-cancelled",
        held=held_row,holdSetupMs=hold_setup_ms,replacementMs=replacement_ms,windowMs=window_ms,windowParts=window_parts,timing=result,observation=job.launch_record})
    assert(ok and cleaned,"original binding fixture failed; fixed observations retained")
    assert(read and cancelled==false and ctx.cancelled()==false,"original binding fixture cancelled")
    return {result="pass",held=held_row,holdSetupMs=hold_setup_ms,replacementMs=replacement_ms,windowMs=window_ms,operations=result.operations,bindings=result.bindings,elapsedMs=result.elapsedMs,
        operationMs=result.operationMs,bindingMs=result.bindingMs,otherMs=result.otherMs,cleanupComplete=true}
end
