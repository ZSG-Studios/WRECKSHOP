local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- Original two-recipient visibility evidence only. Movement restoration and
-- the separate global AddonDenial exercise have different proof requirements.
local function decimal(src,n)
    assert(src.positive(n),"expected a positive exact viewer identity")
    return identity.decimal(n)
end

local function journal(v)
    local j=v.state.journal
    local h,f=j.header,j.footer
    assert(h.kind=="authorityCapture" and h.schemaVersion==1 and h.runId==v.session and
        h.sessionId==v.session and h.process==v.host,"wrong original viewer authority capture")
    local rows=j.rows
    local stop=rows[#rows]
    assert(#rows>0 and f.kind=="end" and f.complete==true and f.stopComplete==true and
        f.droppedRecords==0 and f.incompleteTicks==0 and f.workerTelemetryDrops==0 and
        f.written==#rows and f.attempted==#rows and v.src.positive(f.lastTick) and f.lastTick>=v.anchor+1469
        and stop.kind=="hostStop" and stop.tick==f.lastTick and stop.appExitCode==0,"incomplete Full viewer journal")
    v.decisions,v.applied={},{}
    for i,row in ipairs(rows) do
        assert(v.data.is_object(row) and row.sequence==i and type(row.kind)=="string" and #row.kind>0 and
            row.kind~="authorityCapture" and row.kind~="end","wrong Full viewer journal order")
        if row.kind=="viewerDisplaySettings" then
            assert(not v.settings,"duplicate viewer settings")
            v.settings=row
        elseif row.kind=="viewerDisplayScheduled" then table.insert(v.decisions,row)
        elseif row.kind=="viewerDisplay" then table.insert(v.applied,row) end
    end
    assert(v.settings and #v.decisions==3 and #v.applied==3,"missing or extra viewer application records")
    v.base=j.commits[v.state.launcher.anchorSourceTick]
    assert(v.base and v.base.snapshotStatus=="observed" and v.src.positive(v.base.snapshot.bodyId),
        "missing original Full base commit")
    v.body=v.base.snapshot.bodyId
end

local function snapshot(v,state,owner,x,hits,revision)
    assert(v.data.is_object(state) and state.bodyId==v.body and state.owner==owner and
        state.revision==revision and (revision==0 or v.src.positive(revision)) and state.contacts==hits
        and v.data.is_array(state.positionMm) and #state.positionMm==3 and state.positionMm[1]==x and
        state.positionMm[2]==0 and state.positionMm[3]==0,"viewer body, owner, revision or payload differs")
end

local function publication(v,role,tick)
    local r=v.state.journal.published[identity.publication(role.Peer,role.Epoch,tick)]
    assert(r and r.kind=="publishState" and r.tick==tick and r.epoch==role.Epoch and r.peer==role.Peer,
        "missing original viewer publication for "..role.Role)
    return r
end

-- The shared parser exposes numeric IDs. Retain the original decimal-text
-- check too so zero padding cannot alias a different reviewed observation.
local function client_ids(v,role,sample)
    local line=v.state.traceLines[role][sample.line]
    local body,owner=line:match("^client_observation local_us=%d+ epoch=%d+ tick=%d+ body_id=(%d+) position_mm=%b[] owner=(%S+) ")
    local expected=sample.owner==v.null and "None" or "Some("..decimal(v.src,sample.owner)..")"
    assert(body==decimal(v.src,v.body) and owner==expected,"noncanonical original viewer identity "..role)
end

local function audience(v,role)
    local s,src=v.state,v.src
    local rec,c=s.records[role],v.recipients[role]
    local a=role=="A"
    local phase=s.phases[a and "a-baseline" or "b-first-join"]
    assert(rec.role==role and rec.attempt==1 and src.positive(rec.identity) and rec.identity~=v.host and
        type(rec.log)=="string" and #rec.log>0 and c.Log==rec.log and c.Process==rec.identity and
        c.RunId==v.session and c.SessionId==v.session and c.Complete==true and c.Dropped==0 and
        c.Observations==s.clients[role] and type(c.Observations.cues)=="table",
        "wrong or incomplete original viewer "..role)
    src.header(c.Header,v.session,rec.identity,"client")
    local b=c.Observations.baseline
    assert(b and b.baseline==true and src.positive(b.epoch) and src.positive(b.tick) and src.positive(b.line) and
        rec.baselineEpoch==b.epoch and phase.role==role and phase.attempt==1 and phase.process==rec.identity and
        phase.log==rec.log and phase.epoch==b.epoch and phase.line==b.line and phase.tick==b.tick,
        "original viewer baseline phase differs "..role)
    local admission=s.journal.admissions[b.epoch]
    assert(admission and src.positive(admission.tick) and src.positive(admission.peer) and src.positive(admission.player)
        and admission.epoch==b.epoch and admission.tick<=b.tick and b.tick<=v.anchor+(a and 20 or 784)
        and (a or admission.tick>=v.anchor+184),"wrong original viewer admission "..role)
    local bound={Role=role,Process=rec.identity,Peer=admission.peer,Player=admission.player,Epoch=b.epoch,
        AdmissionTick=admission.tick,AdmissionSequence=admission.sequence,BaselineTick=b.tick,BaselineLine=b.line}
    local pub=publication(v,bound,b.tick)
    assert(pub.sequence>admission.sequence and pub.sequence<v.settings.sequence,"viewer baseline outside original intake")
    bound.BaselinePublication=pub.sequence
    local owner,x,hits=a and v.null or v.roles.A.Player,a and -100 or 100,a and 0 or 1
    snapshot(v,b,owner,x,hits,b.revision)
    client_ids(v,role,b)
    snapshot(v,pub.state,owner,x,hits,b.revision)
    local retired=s.journal.retired[b.epoch]
    assert(not retired or (src.positive(retired.tick) and retired.tick>v.anchor+1469 and
        retired.sequence>v.settings.sequence),"original viewer retired before the final display sample")
    return bound
end

local function commit(v,tick)
    local r=v.state.journal.commits[tick]
    assert(r and r.tick==tick and r.snapshotStatus=="observed" and r.snapshot.bodyId==v.body,
        "unobserved or foreign viewer commit")
    return r
end

-- FixedUpdate writes applied markers and publications before FixedPostUpdate
-- captures the same tick's commit. Compare independent client lines as well.
local function sample(v,tick,expected,after)
    local lane=commit(v,tick)
    local revision=lane.snapshot.revision
    snapshot(v,lane.snapshot,v.roles.B.Player,expected[1],expected[2],revision)
    local refs={}
    for _,name in ipairs({"A","B"}) do
        local role=v.roles[name]
        local pub=publication(v,role,tick)
        local seen=v.recipients[name].Observations.snapshots[tick]
        assert(pub.sequence>after and pub.sequence<lane.sequence and seen and seen.tick==tick and
            seen.epoch==role.Epoch and v.src.positive(seen.line) and seen.line>role.BaselineLine,
            "viewer publication or confirmation order differs "..name)
        local i=name=="A" and 1 or 3
        snapshot(v,pub.state,v.roles.B.Player,expected[i],expected[i+1],revision)
        snapshot(v,seen,v.roles.B.Player,expected[i],expected[i+1],revision)
        client_ids(v,name,seen)
        refs[name]={Publication=pub.sequence,ClientLine=seen.line}
    end
    return lane,refs
end

function verify_authority_transition(v,request,prior,previous,d,r)
    local wake=commit(v,request.WakeTick)
    local b=v.roles.B
    local target=request.WakeTick+1
    local step=request.Step:sub(1,1):lower()..request.Step:sub(2)
    assert(d and d.kind=="viewerDisplayScheduled" and prior.tick==request.PriorTick and prior.sequence<wake.sequence and wake.sequence<d.sequence
        and previous<d.sequence and d.step==step and d.player==b.Player and d.admissionSequence==b.AdmissionSequence
        and d.anchorTick==v.anchor and d.stagedAfterTick==wake.tick and d.targetTick==target and target<request.BeforeTick,
        "wrong original decision or committed wake for "..step)
    local target_commit=commit(v,target)
    assert(r and r.kind=="viewerDisplay" and r.step==step and r.player==b.Player and r.anchorTick==v.anchor and r.targetTick==target
        and r.outcome=="applied" and r.tick==target and d.sequence<r.sequence and r.sequence<target_commit.sequence,
        "viewer transition missed or out of order "..step)
    for _,row in ipairs(v.state.journal.rows) do
        if (row.kind=="publishState" or row.kind=="publishCue") and row.tick==target and
            (row.peer==b.Peer or row.peer==v.roles.A.Peer) then
            assert(r.sequence<row.sequence and row.sequence<target_commit.sequence,"viewer outbound record outside applied-to-commit order")
        end
    end
end

local function transitions(v)
    -- Canonical (X, contacts) and original B's visible (X, contacts).
    local visibility={{-90,2,-90,2},{-80,2,0,2},{-60,3,-60,0},{100,3,100,3}}
    local names={"position-hidden","contact-hidden","grants-restored"}
    local accepted,samples=v.data.array(),v.data.array()
    local b=v.roles.B
    local prior=sample(v,v.requests[1].PriorTick,visibility[1],b.BaselinePublication)
    local previous=v.settings.sequence
    for i,request in ipairs(v.requests) do
        local d,r=v.decisions[i],v.applied[i]
        verify_authority_transition(v,request,prior,previous,d,r)
        accepted[i]={Accepted=true,Signal=names[i],SourceOrdinal=d.sequence,Tick=d.targetTick,RunId=v.session,
            SessionId=v.session,HostProcess=v.host,Player=d.player,AnchorTick=d.anchorTick}
        local lane,refs=sample(v,request.SampleTick,visibility[i+1],r.sequence)
        samples[i]={Signal=names[i],AcceptedSource=d.sequence,AppliedSequence=r.sequence,
            Tick=lane.tick,Commit=lane.sequence,Recipients=refs}
        previous,prior=r.sequence,lane
    end
    return accepted,samples
end

function verify(ctx,flags,state,src,dir,recipients,workers,trace)
    local l=state.launcher
    local v={state=state,src=src,data=state.data,null=state.data.decode("null"),session=l.sessionId,
        sessionText=decimal(src,l.sessionId),anchor=l.anchorTick,host=state.records.Host.identity,
        roles={},recipients=recipients}
    assert(src.positive(v.anchor) and v.anchor<=9007199254740991-1469 and src.positive(v.host) and
        trace.sessionId==v.sessionText and trace.runId==l.runId and trace.processes.authority==decimal(src,v.host),
        "viewer review belongs to another trace")
    local opt={rootdir=dir,anonymous=true}
    local review=import("session.viewer_review",opt)
    review.open(v,ctx,flags,dir)
    journal(v)
    assert(trace.bodyId==decimal(src,v.body),"viewer body differs from normalized checkpoints")
    v.roles.A=audience(v,"A")
    v.roles.B=audience(v,"B")
    local a,b=v.roles.A,v.roles.B
    assert(a.Process~=b.Process and a.Peer~=b.Peer and a.Player~=b.Player and a.Epoch~=b.Epoch and
        a.BaselinePublication<b.AdmissionSequence and trace.processes.A==decimal(src,a.Process) and
        trace.processes.B==decimal(src,b.Process),"original viewers alias or are out of order")
    local settings=review.settings(v)
    local accepted,samples=transitions(v)
    local physical=import("session.viewer_contact",opt).verify(v,workers)
    v.recheck()
    local result={Scope="full-viewer-display-only",Samples=samples,Physical=physical}
    return {PlanSha256=state.pins.Plan,Settings=settings,Numeric={Scope=result.Scope,AnchorSourceSequence=v.base.sequence,
        Roles=v.roles,Accepted=accepted,Result=result}}
end
