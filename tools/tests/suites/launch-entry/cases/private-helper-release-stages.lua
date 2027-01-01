-- The connection release stages that need the real published helper (WS-158):
-- helper binding, content verification and content removal. Each uses its own
-- session, provisions with the published server, breaks one input, requires the
-- release to report that stage, restores the input and releases to completion.
-- No Host, client, issuer or window.
-- A first session stops inside prepare after provisioning and must release
-- without leaving its credentials. Sessions start from the prepared supervisor,
-- as live-session does, so preparation runs under the role input holder.
function check(ctx,row,spec,work)
    assert(row.id=="private-helper-release-stages" and spec.id==row.id and
        spec.kind=="native-private-helper-release" and ctx.name=="launch-entry" and ctx.offline==true and
        ctx.host=="windows" and ctx.target=="windows" and ctx.host_arch=="x86_64" and
        ctx.target_arch=="x86_64" and not ctx.slot and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
        "original Windows release fixture required")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local build=import("tools.pipeline.core.build",opt)
    local connection=import("tools.pipeline.domains.daybreak.connection",opt)
    local process=import("tools.pipeline.domains.launch.process",opt)
    local server=path.join(ctx.root,".data/build/live/server/wreckshop.exe")
    local published=data.read(server..".build.json")
    assert(published.role=="server" and published.trial==false and type(published.privateHelper)=="table",
        "ordinary server publication required")
    local helper=published.privateHelper.sha256
    assert(type(helper)=="string" and #helper==64 and helper:match("^[A-F0-9]+$"),
        "published helper identity unavailable")

    -- A fixed code only: no error text, path or private value is kept.
    local reasons={
        {"role or worker sources changed since packaging","sources-changed-since-packaging"},
        {"private-files receipt mismatch","receipt-mismatch"},
        {"private-files pin changed","private-files-pin-changed"},
        {"wrong role image or target","role-image-or-target-differs"},
        {"server worker and role receipt disagree","server-worker-differs-from-receipt"},
        {"private operation or cleanup failed","private-operation-failed"},
        {"private operation exceeded original child deadline","private-operation-deadline"},
        {"private session deadline or cancellation","private-session-deadline"},
        {"original provisioning image changed","provisioning-image-changed"},
        {"original provisioning receipt changed","provisioning-receipt-changed"},
        {"original helper handoff","helper-handoff-differs"},
        {"release accepted a broken","release-accepted-broken-input"},
        {"wrong release stage","wrong-release-stage"},
        {"Native launcher ","native-launcher-failed"},
        {"server image not ready","server-image-not-ready"}}
    local function reason(problem)
        local text=tostring(problem)
        for _,row in ipairs(reasons) do
            if text:find(row[1],1,true) then return row[2] end
        end
        return "unclassified"
    end
    -- Where each unfinished child stopped: the launch record's fixed codes only.
    local function unfinished_children(job)
        local children=data.array()
        for _,attempt in ipairs(job.launch_record.processes) do
            if attempt.substep~="complete" then
                table.insert(children,{substep=attempt.substep,
                    kind=attempt.start and attempt.start.kind,osErrorCode=attempt.start and attempt.start.osErrorCode})
            end
        end
        return children
    end
    local observation=path.join(work,"release-stage-observation.json")

    -- A publication older than the sources refuses inside prepare, before any
    -- input is broken. That is a missing precondition, never a stage result.
    local probe=table.copy(ctx)
    probe.work_dir,probe.launch_record=path.join(work,"precondition"),{processes=data.array()}
    os.mkdir(probe.work_dir)
    local current,stale=pcall(build.private_role,probe,build.env(probe),server,helper)
    if not current then
        data.write(observation,{schemaVersion=1,result="precondition-missing",reason=reason(stale),
            stages=data.array()})
        raise("current server publication required: %s",reason(stale))
    end

    local observed={}
    local function session(name)
        local job=table.copy(ctx)
        job.work_dir,job.launch_record=path.join(work,name),{processes=data.array()}
        os.mkdir(job.work_dir)
        local e=process.prepare_role_hashing(job)
        return job,e,{image=published.program,receipt=e.files.file_hash(server..".build.json")}
    end
    local function released_clean(job,owner,label)
        assert(not os.isdir(path.join(job.work_dir,"connection")) and not os.isdir(owner.directory),
            "release left private content at "..label)
    end

    -- A release that holds its inputs compares them completely once. A second
    -- complete comparison is what used up the cleanup allowance.
    local function compared_once(job)
        local report=job.launch_record.daybreakConnectionRelease
        assert(report.completeBindings==1 and report.heldBindings>0,
            "release repeated its complete comparison")
    end

    -- The session is cancelled once provisioning has written its last file, so
    -- prepare stops before it has read any of them back.
    local function stopped_preparation()
        local job,e,expected=session("preparation")
        local owner
        local provisioned,preparing=false,false
        local prior=job.cancelled
        -- Only prepare sees it, so release keeps its ordinary cleanup path.
        job.cancelled=function()
            if preparing then
                provisioned=provisioned or os.isfile(path.join(owner.directory,"tickets.list"))
            end
            return (preparing and provisioned) or prior()
        end
        local completed=false
        local step="open"
        local prepare_ms
        local ok,problem=pcall(function()
            owner=connection.open(job,e,server,helper,os.mclock()+60000,expected)
            step="prepare"
            preparing=true
            local started=os.mclock()
            local prepared,failure=pcall(owner.prepare,"127.0.0.1:34567")
            prepare_ms=os.mclock()-started
            preparing=false
            assert(not prepared,"preparation ignored its cancellation")
            if not provisioned then raise("%s",failure) end
            step="release"
            assert(owner.release()==true,"release after a stopped preparation did not complete")
            completed=true
        end)
        -- The recovery release below replaces this report.
        local report=job.launch_record.daybreakConnectionRelease
        report=report and table.copy(report)
        -- A failed stage still tries to release. Files of a provision child with
        -- no confirmed terminal are refused as unknown and stay.
        if owner and not completed then pcall(owner.release) end
        table.insert(observed,{stage="preparation",refused=ok,restored=true,completed=completed,
            step=step,reason=not ok and reason(problem) or nil,prepareMs=prepare_ms,
            serverStartMs=job.launch_record.serverStartMs,
            children=not ok and unfinished_children(job) or nil,report=report,
            recoveryReport=job.launch_record.daybreakConnectionRelease})
        assert(ok and completed,"release stage case failed: preparation")
        compared_once(job)
        released_clean(job,owner,"preparation")
        -- WS-266: preparation starts the server image once before it publishes anything.
        assert(job.launch_record.serverStartMs,"server image was not started before preparation")
    end

    -- break_input returns the function that restores what it broke.
    local function stage_refused(name,stage,break_input,check_refused)
        local job,e,expected=session(name)
        local owner,restore
        local completed=false
        local step="open"
        local ok,problem=pcall(function()
            owner=connection.open(job,e,server,helper,os.mclock()+60000,expected)
            step="prepare"
            owner.prepare("127.0.0.1:34567")
            step="break"
            restore=break_input(owner,expected)
            step="release"
            assert(not pcall(owner.release),"release accepted a broken "..stage)
            local report=job.launch_record.daybreakConnectionRelease
            assert(report and report.stage==stage and report.status=="entered",
                "wrong release stage: "..tostring(report and report.stage))
        end)
        -- The recovery release below replaces this report.
        local report=job.launch_record.daybreakConnectionRelease
        report=report and table.copy(report)
        -- Restore and release on every path, so no credential stays behind.
        local restored=not restore or pcall(restore)
        if owner then
            local released,value=pcall(owner.release)
            completed=released and value==true
        end
        -- A step before "release" means nothing was tested at this stage.
        table.insert(observed,{stage=stage,refused=ok,restored=restored,completed=completed,
            step=step,reason=not ok and reason(problem) or nil,report=report,
            serverStartMs=job.launch_record.serverStartMs,
            children=not ok and unfinished_children(job) or nil,
            recoveryReport=job.launch_record.daybreakConnectionRelease})
        assert(ok and restored and completed,"release stage case failed: "..stage)
        compared_once(job)
        if check_refused then check_refused(report) end
        released_clean(job,owner,stage)
    end

    local ok=pcall(function()
        stopped_preparation()
        stage_refused("binding","original-helper-binding",function(_,expected)
            local image=expected.image
            expected.image=string.rep("0",64)
            return function() expected.image=image end
        end)
        -- The first release here cannot hold its inputs: a writer handle, never
        -- written, is open on the receipt. It must refuse at the same stage
        -- with complete comparisons only.
        stage_refused("verify","original-content-verification",function(owner)
            local file=path.join(owner.directory,"policy.toml")
            local raw=io.readfile(file,{encoding="binary"})
            -- The writer first: if it cannot open, policy.toml is still intact.
            local writer=assert(io.open(server..".build.json","ab"))
            io.writefile(file,raw.."#",{encoding="binary"})
            return function()
                writer:close()
                io.writefile(file,raw,{encoding="binary"})
            end
        end,function(report)
            assert(report.completeBindings>1 and report.heldBindings==0,
                "refused hold did not fall back to complete comparisons")
        end)
        -- An open reader without delete sharing makes the helper's remove fail.
        stage_refused("remove","original-content-removal",function(owner)
            local held=assert(io.open(path.join(owner.directory,"policy.toml"),"rb"))
            return function() held:close() end
        end)
        -- WS-002: the replacement ticket written while its issue failed. No Host
        -- runs, so the issue fails. The file is then made by the private writer
        -- under another name and renamed, which keeps its access list. Release
        -- takes the recorded name as its own and still refuses an unknown file;
        -- released_clean proves the late ticket was removed.
        stage_refused("late-ticket","original-private-content",function(owner)
            assert(not pcall(owner.issue_early,"B",1),"issue completed without a Host")
            local late=path.join(owner.directory,"late")
            owner.write(late,"late-ticket")
            os.mv(late,path.join(owner.directory,"issued-1.token"))
            local unknown=path.join(owner.directory,"unknown")
            io.writefile(unknown,"unknown")
            return function()
                assert(os.isfile(unknown),"refused release removed unknown content")
                os.rm(unknown)
            end
        end)
    end)
    data.write(observation,{schemaVersion=1,result=ok and "pass" or "fail",stages=observed})
    assert(ok,"original release stage case failed; fixed evidence retained")
    assert(ctx.cancelled()==false,"original release stage case cancelled")
    return {result="pass",stages=#observed,cleanupComplete=true,helperSha256=helper}
end
