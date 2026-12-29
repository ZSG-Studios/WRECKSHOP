-- Join a closed launcher receipt, its reviewed materialized plan and the
-- original public journals. No fixture inputs or generated pins participate.
local leaves={Receipt="result.json",Launcher="launcher.json",Plan="materialized-plan.json",
    Authority="host.trace.jsonl.authority.jsonl",Worker="worker.log",WorkerLifetime="worker.log.lifetime-1.jsonl",
    A="client-a.log",B="client-b.log"}

local function check_paths(p,s,review)
    for _,name in ipairs({"Receipt","Launcher","Plan","Authority","Worker","WorkerLifetime","A","B",
                           "Manifest","References","Metadata"}) do
        p.evidence.pin(p,s[name],review.Leg.." "..name,leaves[name])
    end
    for key in pairs(leaves) do
        local base=(key=="Receipt" or key=="Launcher" or key=="Plan") and s.Launcher or s.Authority
        local dir=path.directory(path.absolute(s[key].Path))
        local expected=path.directory(path.absolute(base.Path))
        assert(path.filename(dir)==review.RunId and p.platform.same_folder(dir,expected),"foreign run folder for "..key)
    end
end

local function finish(p,review,rows,stored)
    local h,last=p.common,rows[#rows]
    local count=#rows-2
    local segment=review.LauncherAnchor+812
    assert(h.matches(rows[1],{kind="authorityCapture",schemaVersion=1,runId=review.Run,
        sessionId=review.Run,process=review.Host}) and
        h.matches(last,{kind="end",complete=true,stopComplete=true,attempted=count,written=count,
            droppedRecords=0,incompleteTicks=0,workerTelemetryDrops=0}) and
        h.integer(last.lastTick) and last.lastTick>=segment+57,"unbound or incomplete public Host journal")
    for i=2,#rows-1 do
        local r=rows[i]
        assert(type(r.kind)=="string" and #r.kind>0 and r.kind~="authorityCapture" and r.kind~="end"
            and r.sequence==i-1 and (r.kind~="laneCommit" or h.integer(r.tick)),"wrong Host framing or sequence")
    end
    local status,witness=p.finish.witness(h,rows,review.Leg,segment)
    assert(status=="bound" and p.data.is_object(rows[witness.LaneCommitSequence+1].snapshot),
        "missing closed Host finish "..status)
    assert(stored.AuthorityClosed==true and p.finish.retained(h,stored,witness)=="pass",
        "retained launcher finish differs from closed Host")
    return witness
end

local function timing(p,review,launcher,m,rows,raw,refs)
    local h=p.common
    local fact=launcher.trialHandoff.retainedFact
    assert(h.integer(launcher.anchorSourceTick) and launcher.anchorLeadTicks==2700 and
        launcher.anchorSourceTick==review.LauncherAnchor-2700 and h.matches(fact,{Run=review.Run,Session=review.Run,
        HostProcess=review.Host,WorkerProcess=m.Processes.Worker,Tick=launcher.anchorSourceTick}) and
        type(fact.SourceSequence)=="number" and h.integer(fact.SourceSequence),"wrong retained trial anchor")
    local lane=rows[fact.SourceSequence+1]
    local off,len=fact.SourceByteOffset,fact.SourceByteLength
    assert(h.matches(lane,{kind="laneCommit",snapshotStatus="observed",tick=fact.Tick,sequence=fact.SourceSequence})
        and type(off)=="number" and type(len)=="number"
        and h.integer(off) and h.integer(len) and len>0 and len<=8192 and off<=#raw-len and raw:byte(off)==10
        and raw:find("\n",off+1,true)==off+len,"wrong retained trial row boundary")
    local span=raw:sub(off+1,off+len)
    assert(p.evidence.digest(p,span)==launcher.trialHandoff.retainedRowSha256 and
        p.evidence.encode(p,p.evidence.row(p,span))==p.evidence.encode(p,lane),"wrong retained trial row bytes")
    local pins,seen,original={},{},{}
    for _,group in ipairs({"RawArrivals","SourceSlots"}) do
        pins[group]={}
        assert(p.data.is_array(refs[group].Sequences),"missing independent "..group)
        for _,sequence in ipairs(refs[group].Sequences) do
            assert(h.integer(sequence) and not pins[group][sequence],"invalid or repeated "..group.." ordinal")
            pins[group][sequence]=true
        end
    end
    for _,r in ipairs(rows) do
        if r.kind=="gameplayTrial" and r.eventKind=="rawArrival" and r.arrivalKind=="original" then
            assert(pins.RawArrivals[r.sequence] and h.integer(r.arrivalOrdinal) and h.integer(r.arrivalTick)
                and not original[r.arrivalOrdinal],"unobserved or duplicate original arrival")
            original[r.arrivalOrdinal]=r
        elseif r.kind=="gameplayTrial" and r.eventKind=="sourceSlot" then
            local id=r.originalArrivalOrdinal
            local a=original[id]
            assert(a and not seen[id] and pins.SourceSlots[r.sequence] and r.availableTick==a.arrivalTick and
                h.integer(r.sourceTick) and r.availableTick<=r.sourceTick and a.sequence<r.sequence and
                r.event==a.event and r.occurrenceRef==a.occurrenceRef,"original arrival differs from source slot")
            seen[id]=true
        end
    end
    assert(h.count(seen)==5 and h.count(original)==5,"incomplete original arrival ledger")
end

local function digest(value)
    return type(value)=="string" and #value==64 and value:match("^[0-9A-F]+$")
end

function inspect(p,leg,s)
    local h,ioe=p.common,p.evidence
    local rev=s.Reviewed
    assert(rev.Leg==leg and h.capture_id(rev.Run) and h.capture_id(rev.Host) and type(rev.RunId)=="string"
        and #rev.RunId>0 and h.integer(rev.LauncherAnchor) and rev.LauncherAnchor<=9007199254740991-869,
        "missing reviewed leg, session, Host or anchor")
    assert(digest(rev.HostAcceptanceSha256) and digest(rev.SelectionSha256),
        "missing independent Host acceptance or selection digest for "..leg)
    check_paths(p,s,rev)
    local mode,anchor=h.policy(leg).mode,rev.LauncherAnchor
    local plan,receipt,launcher=ioe.document(p,s.Plan),ioe.document(p,s.Receipt),ioe.document(p,s.Launcher)
    assert(rev.PlanSha256==s.Plan.Sha256 and h.matches(plan,{Mode=mode,AnchorTick=anchor,
        SegmentTick=anchor+812,FinalTick=anchor+869}),"materialized gameplay plan differs")
    assert(h.matches(receipt,{run=rev.RunId,mode=mode,result="pass",exitCode=0,sessionId=rev.Run,
        evidenceLayer="gameplay-trial-launcher-collection",launcher=leaves.Launcher,launcherSha256=s.Launcher.Sha256,
        hostAcceptanceSha256=rev.HostAcceptanceSha256,selectionSha256=rev.SelectionSha256,
        materializedPlanSha256=rev.PlanSha256}),"wrong original terminal receipt")
    local pass=launcher.trialHandoff
    assert(h.matches(launcher,{schemaVersion=1,mode=mode,runId=rev.RunId,sessionId=rev.Run,
        anchorTick=anchor,materializedPlanSha256=rev.PlanSha256}) and h.matches(pass,
        {status="host-bound",mode=mode,run=rev.RunId,NormalIdentitySetup=true,DeadlinesMet=true,
         hostAcceptanceSha256=rev.HostAcceptanceSha256,selectionSha256=rev.SelectionSha256,
         TerminalComplete=true,authorityLog=leaves.Authority,authoritySha256=s.Authority.Sha256}),
        "unbound or incomplete selected launcher")
    local m,refs,meta=ioe.document(p,s.Manifest),ioe.document(p,s.References),ioe.document(p,s.Metadata)
    for field in pairs(meta) do assert(field:lower()~="launcher","prefilled launcher in independent metadata") end
    assert(h.matches(m,{Run=rev.Run,Session=rev.Run,LauncherAnchor=anchor}) and m.Processes.Authority==rev.Host,
        "foreign reviewed trial manifest")
    assert(p.data.is_array(launcher.processes) and #launcher.processes==3 and
        p.data.is_array(launcher.workers) and #launcher.workers==1,"missing unique role terminals")
    local records={Authority=launcher.processes[1],A=launcher.processes[2],B=launcher.processes[3],Worker=launcher.workers[1]}
    local seen={}
    for role,record in pairs(records) do
        local pin=s[role].Sha256
        assert(pin==m.Originals[role] and pin==refs.Originals[role] and pin==meta.Origins[role].Sha256,
            "different original "..role)
        assert(h.capture_id(record.identity) and not seen[record.identity] and record.identity==m.Processes[role]
               and h.matches(meta.Origins[role],{Run=rev.Run,Session=rev.Run,Process=record.identity}) and record.exit==0 and
               type(record.exitedAt)=="string" and #record.exitedAt>0 and record.role==(role=="Authority" and "Host" or role),
               "wrong original terminal "..role)
        seen[record.identity]=true
        assert((role=="Authority" and record.authority==leaves.Authority) or
            (role~="Authority" and record.log==leaves[role]),"wrong original log "..role)
        if role=="Worker" then
            assert(h.integer(record.pid) and record.pid==meta.Worker.pid,"wrong worker PID")
            assert(record.sha256==pin and h.integer(record.incarnation) and record.incarnation==meta.Worker.incarnation,
                "launcher worker log or incarnation differs from the reviewed original")
        else assert(record.stop=="Clean","missing clean stop for "..role) end
    end
    local lifetime=s.WorkerLifetime
    p.workerLifetimes=p.workerLifetimes or {}
    assert(not p.workerLifetimes[lifetime.Sha256],"Selected legs reused one native Worker lifetime")
    p.disk.worker_lifetime(h,records.Authority,records.Worker,rev.Run,ioe.original(p,lifetime),lifetime.Sha256,
        function(raw) return ioe.row(p,raw) end,h.identifier)
    p.workerLifetimes[lifetime.Sha256]=leg
    local worker,reason=p.disk.worker_rows(h,meta.Worker,ioe.lines(p,s.Worker,"Worker"))
    assert(worker,reason or "missing complete worker stream")
    local rows,raw=ioe.lines(p,s.Authority,"Authority")
    local witness=finish(p,rev,rows,pass.observedFinish)
    timing(p,rev,launcher,m,rows,raw,refs)
    for _,role in ipairs({"A","B"}) do
        local b=pass.Baselines[role]
        assert(p.data.is_object(b.Record) and p.data.is_object(b.Header) and p.data.is_object(b.Phase),
            "missing selected baseline records "..role)
        assert(h.equal(b.Record,records[role]) and records[role].attempt==1 and
            records[role].trace=="client-"..role:lower()..".trace.jsonl",
            "selected baseline differs from original registration "..role)
    end
    meta.Launcher={NormalIdentitySetup=pass.NormalIdentitySetup,DeadlinesMet=pass.DeadlinesMet,
        TerminalComplete=pass.TerminalComplete,observedFinish=pass.observedFinish,Baselines=pass.Baselines,
        hostAcceptanceSha256=pass.hostAcceptanceSha256,selectionSha256=pass.selectionSha256,
        WorkerLifetime=records.Worker.lifetime}
    return {draft=meta,manifest=m,refs=refs,rows=rows,worker=worker,witness=witness}
end
