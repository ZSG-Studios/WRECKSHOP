-- Offline: each refusal of the pre-issued replacement ticket (WS-002), on a built
-- journal and fake files. No process is started. Without early_ticket the import fails.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local early=import("tools.pipeline.domains.daybreak.early_ticket",opt)
    local function decimal(v) return tostring(v) end
    local function refused(reason,action,...)
        local ok,cause=pcall(action,...)
        assert(not ok and tostring(cause):find(reason,1,true),"missing refusal: "..reason)
    end

    for _,mode in ipairs({"Full","EarlyMovement","Steady"}) do
        refused("outside RejoinVariant",early.slot,mode)
    end
    local slot=early.slot("RejoinVariant")
    refused("unavailable or reused",slot.take)
    slot.hold({evidenceId="issue-b2"})
    refused("unavailable or reused",slot.hold,{})
    assert(slot.take().evidenceId=="issue-b2" and slot.held().evidenceId=="issue-b2","held ticket differs")
    refused("unavailable or reused",slot.take)

    early.check_life(1000,1045)
    refused("life too short",early.check_life,1000,1046)

    local function row(sequence,kind,epoch,tick,player)
        return {sequence=sequence,kind=kind,epoch=epoch,tick=tick,player=player or 2}
    end
    local first,other=row(1,"admittedPeer",7,100),row(2,"admittedPeer",3,110,1)
    local gone,second=row(3,"retiredPeer",7,300),row(4,"admittedPeer",8,320)
    local admissions={["7"]=first,["8"]=second}
    early.check_before_start({first,other},admissions,"7",decimal)
    refused("observation missing",early.check_before_start,{first},{},"7",decimal)
    refused("original B retired",early.check_before_start,{first,gone},admissions,"7",decimal)
    refused("admitted before the replacement",early.check_before_start,{first,second},admissions,"7",decimal)

    local issue={evidenceId="issue-b2",firstEvidenceId="issue-b1",issuedAt=1000,hostTick=90,readTick=92}
    local closed={first,other,gone,second}
    local record=early.verify(closed,admissions,"7","8",issue,"issue-b2",decimal)
    assert(record.preIssued and record.lossTick==300 and record.admissionTick==320 and #record.limits==3,
        "record differs")
    refused("observation missing",early.verify,closed,{},"7","8",issue,"issue-b2",decimal)
    refused("admissions differ",early.verify,{first,gone},admissions,"7","8",issue,"issue-b2",decimal)
    refused("admissions differ",early.verify,{first,gone,second,row(5,"admittedPeer",9,400)},
        admissions,"7","8",issue,"issue-b2",decimal)
    refused("admissions differ",early.verify,closed,admissions,"7","9",issue,"issue-b2",decimal)
    refused("binding differs",early.verify,closed,admissions,"7","8",issue,"issue-b1",decimal)
    refused("order differs",early.verify,{first,second},admissions,"7","8",issue,"issue-b2",decimal)
    issue.hostTick=301
    refused("order differs",early.verify,closed,admissions,"7","8",issue,"issue-b2",decimal)
    -- Requested before B's admission at tick 100 but read after it.
    issue.hostTick,issue.readTick=90,101
    refused("order differs",early.verify,closed,admissions,"7","8",issue,"issue-b2",decimal)

    -- The held ticket is removed after every other credential, and only if recorded.
    local tracked={}
    for index=1,16 do tracked["f"..index]="D" end
    tracked.b2="D"
    local order=early.removal_order(tracked,"b2")
    assert(#order==17 and order[17]=="b2","held ticket is not removed last")
    local listed={}
    for _,file in ipairs(order) do assert(tracked[file] and not listed[file],"unrecorded removal");listed[file]=true end
    assert(#early.removal_order(tracked,nil)==17 and #early.removal_order(tracked,"absent")==17,"removal list differs")

    -- The connection's release, with no helper, build or process.
    local connection=import("tools.pipeline.domains.daybreak.connection",opt)
    local e={envs={},host="windows",exe_suffix=".exe",target_triple="x86_64-pc-windows-gnullvm",
        files=import("tools.pipeline.domains.build.files",opt),rustc="rustc",linker="linker"}
    local function session(name)
        local job={root=ctx.root,host="windows",work_dir=path.join(ctx.work_dir,name),launch_record={},
            cancelled=function() return false end}
        os.mkdir(job.work_dir)
        return job,connection.open(job,e,path.join(ctx.work_dir,"wreckshop.exe"),string.rep("A",64),os.mclock()+60000,
            {image=string.rep("B",64),receipt=string.rep("C",64)})
    end
    local function refused_at(job,object,stage)
        assert(not pcall(object.release),"release accepted at "..stage)
        local report=job.launch_record.daybreakConnectionRelease
        assert(report and report.stage==stage,"wrong release stage: "..tostring(report and report.stage))
    end

    -- The Host wrote the ticket while its issue failed: release takes it as its
    -- own output and reads it. Reading needs the helper, absent here, so it stops
    -- in that stage. An unknown file is still refused.
    local job,object=session("late-ticket")
    assert(not pcall(object.issue_early,"B",1),"issue without a helper succeeded")
    os.mkdir(object.directory)
    local late=path.join(object.directory,"issued-1.token")
    local unknown=path.join(object.directory,"unknown")
    io.writefile(late,"late")
    refused_at(job,object,"original-own-output")
    os.rm(late);io.writefile(unknown,"unknown")
    refused_at(job,object,"original-private-content")
    os.rm(unknown);os.rmdir(object.directory)
    assert(object.release()==true,"retried release refused")

    -- The role hold ends before the release takes its own.
    job,object=session("order")
    local closed_at
    e.role_start={holder={close=function() closed_at=job.launch_record.daybreakConnectionRelease.stage end}}
    assert(object.release()==true and closed_at=="input-contract" and not e.role_start,"role hold ended late")

    -- A close that failed at the replacement's stop still fails the release.
    job,object=session("failed-close")
    e.role_start={holder={close=function() raise("role input holder exit unconfirmed") end}}
    assert(not pcall(object.release_role_hold) and not e.role_start,"failed close not reported")
    refused("exit unconfirmed",object.release)
    return true
end
