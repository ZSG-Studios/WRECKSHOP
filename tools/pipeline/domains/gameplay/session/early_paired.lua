-- Paired EarlyMovement only. Launcher intervals bracket callbacks. They are
-- neither native Connect timestamps nor measurements of admission latency.
local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
local null=import("core.base.json",{anonymous=true}).purenull
local suffixes={".ready",".release",".connecting"}

local function milliseconds(value)
    -- The original launcher may serialize integral clock values as doubles.
    if type(value)=="table" and type(value[false])=="string" then
        value=tonumber(value[false]:match("^(%d+)%.0+$") or "")
    end
    assert(type(value)=="number" and value>=0 and value<=9007199254740991 and value%1==0,
           "invalid paired launcher clock")
    return value
end

local function chronology(t)
    assert(t.clock=="xmake-os.mclock-ms","wrong paired clock")
    local limit,last=milliseconds(t.deadlineMs),0
    local function edge(value)
        local n=milliseconds(value)
        assert(n>=last and n<limit,"late or reversed paired boundary")
        last=n
        return n
    end
    local out={Clock=t.clock,Cold={},Release={}}
    for _,role in ipairs({"Host","A","B"}) do
        local span=t.roleStarts[role]
        assert(span.attempt==1,"wrong paired attempt")
        if role=="A" then edge(t.firstClientRequestedMs) end
        local start=edge(span.controllerEnteredMs)
        edge(span.requestEnteredMs)
        edge(span.requestReturnedMs)
        edge(span.processStartEnteredMs)
        edge(span.processStartReturnedMs)
        local running=edge(span.runningObservedMs)
        edge(span.startedReturnedMs)
        local done=edge(span.controllerReturnedMs)
        out.Cold[role]={EnteredMs=start,RunningObservedMs=running,ReturnedMs=done}
    end
    local function boundary(b)
        local entered=edge(b.enteredMs)
        local returned=edge(b.returnedMs)
        local verified=edge(b.verifiedMs)
        return {EnteredMs=entered,ReturnedMs=returned,VerifiedMs=verified}
    end
    out.Ready=boundary(t.pairedReadiness.ready)
    out.Release.A=boundary(t.pairedReadiness.release.A)
    out.Release.B=boundary(t.pairedReadiness.release.B)
    return out
end

function begin(s,src)
    local l,p=s.launcher,s.plan
    local timing=l.earlyStartup
    if l.pairedReadinessVersion==nil then
        assert(not timing or timing.pairedReadiness==nil,"missing paired collection binding")
        for name in pairs(l.logSha256 or {}) do
            for _,suffix in ipairs(suffixes) do
                assert(name:sub(-#suffix)~=suffix,"unbound paired marker")
            end
        end
        return
    end
    assert(l.pairedReadinessVersion==1 and timing and timing.pairedReadiness and
        p.BeforeB=="a-exit" and p.AnchorTick==l.anchorTick and type(p.AnchorTick)=="number" and
        src.positive(p.AnchorTick),"missing paired launch or plan")
    local order={"Host","host-ready","A","a-baseline","a-entry","a-held-inside","a-exit","B","b-first-join"}
    for i,key in ipairs(order) do
        local step=p.Steps[i]
        if key=="Host" or key=="A" or key=="B" then
            assert(step.Action=="Start" and step.Role==key and (key~="B" or step.Script==nil),
                   "wrong paired logical start")
        else
            assert(step.Action=="Wait" and step.Signal==key and step.Role==(i==2 and "Host" or i==9 and "B" or "A"),
                   "wrong paired wait order")
        end
    end
    local result=chronology(timing)
    for name in pairs(l.logSha256) do
        for _,suffix in ipairs(suffixes) do
            if name:sub(-#suffix)==suffix then
                assert(name=="client-a.trace.jsonl"..suffix or name=="client-b.trace.jsonl"..suffix,
                       "unexpected paired marker source")
            end
        end
    end
    local phases={}
    assert(s.data.is_array(l.phases),"missing original paired checkpoints")
    for _,phase in ipairs(l.phases) do
        assert(not phases[phase.signal],"duplicate paired checkpoint")
        phases[phase.signal]=phase
    end
    s.paired={result=result,phases=phases,clients={}}
    return result
end

-- The decimal capture is the game process identity, not the supervisor nonce.
local function offset(decimal,n)
    local result=""
    for i=#decimal,1,-1 do
        local digit=tonumber(decimal:sub(i,i))+n
        result=tostring(digit%10)..result
        n=math.floor(digit/10)
    end
    return (n>0 and tostring(n) or "")..result
end

local function retained(s,src,file,pin,limit)
    assert(src.pin(pin) and not s.files[file],"missing or repeated paired source")
    local raw=src.read(file,pin,false,limit)
    s.files[file]=pin
    return raw
end

function client(s,src,r,text,read)
    local role,session=r.role,s.launcher.sessionId
    local id=identity.decimal(session)
    local process=identity.decimal(r.identity)
    assert(process==offset(id,role=="A" and 2 or 3) and r.pid<=4294967295 and r.postStopJobEmpty==true and
           r.trace==(role=="A" and "client-a" or "client-b")..".trace.jsonl","wrong paired client identity")
    local root=path.directory(s.paths.Launcher)
    local expected=table.concat({"v1",id,id,role,"1",process,identity.decimal(r.pid)}," ")
    local markers={}
    for _,suffix in ipairs(suffixes) do
        local leaf=r.trace..suffix
        local pin=s.logSha256[leaf]
        assert(retained(s,src,path.join(root,role..".trace.jsonl"..suffix),pin,#expected)==expected and
               retained(s,src,src.basename(s.logs,leaf),pin,#expected)==expected,"wrong paired marker bytes")
        markers[suffix:sub(2)]=pin
    end
    for _,key in ipairs({"running","exit","terminal"}) do
        local digest=key=="terminal" and r.terminal_sha256:upper() or r[key.."Sha256"]
        local row=s.data.decode(retained(s,src,path.join(root,role,key..".json"),digest,131072),key)
        local capture=row
        if key=="terminal" then capture=assert(row.capture_status,"missing paired capture status") end
        assert(row.schema==1 and row.pid==r.pid and capture.pid==r.pid and capture.capture==r.capture and
            (key=="running" or row.code==0) and (key~="terminal" or
            (capture.schema==1 and capture.final==true and row.cancelled==false and row.timed_out==false and
             row.cleanup_failed==false and row.post_stop_job_empty==true)),
            "wrong original paired native lifetime")
        if key=="terminal" then
            assert(s.data.is_array(capture.streams) and #capture.streams==2,"missing paired stream closure")
            for i,stream in ipairs(capture.streams) do
                assert(stream.name==r.streams[i].name and stream.state=="closed" and stream.bytes==r.streams[i].bytes,
                       "paired native stream differs")
            end
        end
    end
    local lines=src.lines(read(r.trace))
    src.header(s.data.decode(lines[1],"paired header"),session,r.identity,"client")
    for i=2,#lines-1 do
        local row=s.data.decode(lines[i],"paired timing row")
        assert(row.sequence==i-1 and (row.kind=="frame" or row.kind=="link"),"paired client trace gap")
    end
    local footer=s.data.decode(lines[#lines],"paired footer")
    assert(#lines>=3 and footer.kind=="end" and footer.attempted==#lines-2 and
           footer.written==footer.attempted and footer.droppedRecords==0,"incomplete paired client trace")
    local c=src.client(src.lines(text),s.data)
    assert(c.baseline.epoch==r.baselineEpoch,"paired first baseline epoch differs")
    s.paired.clients[role]=c
    s.paired.result[role]={Process=r.identity,Pid=r.pid,Capture=r.capture,Markers=markers,
        TraceSha256=s.logSha256[r.trace],Epoch=c.baseline.epoch,FirstTick=c.baseline.tick,Line=c.baseline.line}
end

-- The producer records the publication inside FixedUpdate and journals
-- the matching committed snapshot in FixedPostUpdate.
function authority(s,j,src)
    local pair,anchor=s.paired,s.launcher.anchorTick
    local a,b=pair.clients.A.baseline,pair.clients.B.baseline
    local aa,bb=j.admissions[a.epoch],j.admissions[b.epoch]
    assert(aa and bb and aa.player~=bb.player and aa.peer~=bb.peer and a.epoch~=b.epoch and
           src.positive(aa.tick) and src.positive(bb.tick) and aa.tick<=a.tick and bb.tick<=b.tick and
           bb.tick>=anchor+184 and b.tick>anchor+184 and a.bodyId==b.bodyId,
           "unmatched paired baseline admissions")
    local function check(role,name,delta,baseline,x,hits,owner)
        local row,phase,signal=s.records[role],pair.phases[name],s.plan.Signals[name]
        local client=pair.clients[role]
        local bound=anchor+delta
        local seen=baseline and client.baseline or client.snapshots[bound]
        assert(seen and seen.baseline==baseline and phase and signal and signal.SourceRole==role and
               phase.role==role and phase.attempt==1 and phase.process==row.identity and phase.log==row.log and
               phase.line==seen.line and phase.tick==seen.tick and phase.epoch==seen.epoch and
               ((baseline and signal.Kind=="FirstBaseline" and signal.ByTick==bound and seen.tick<=bound)
                or (not baseline and signal.Kind=="ConfirmedTick" and signal.Tick==bound and seen.tick==bound)),
               "missing or incorrect paired checkpoint "..name)
        local admission=j.admissions[seen.epoch]
        local pub=j.published[identity.publication(admission.peer,seen.epoch,seen.tick)]
        local lane,prior=j.commits[seen.tick],j.commits[seen.tick-1]
        assert(pub and lane and pub.sequence>admission.sequence and pub.sequence<lane.sequence and
               (seen.tick==1 or (prior and prior.sequence<pub.sequence)) and
               src.positive(seen.revision),"missing paired publication "..name)
        local function state(v)
            assert(v and v.bodyId==a.bodyId and v.owner==owner and v.contacts==hits and
                   v.revision==seen.revision and #v.positionMm==3 and v.positionMm[1]==x and
                   v.positionMm[2]==0 and v.positionMm[3]==0,"wrong paired snapshot "..name)
        end
        state(seen)
        state(pub.state)
        state(lane.snapshot)
        if baseline then
            local out=pair.result[role]
            out.AdmissionTick,out.AdmissionSequence=admission.tick,admission.sequence
            out.PublicationSequence,out.CommitSequence=pub.sequence,lane.sequence
        end
        return lane.sequence
    end
    check("A","a-baseline",20,true,-100,0,null)
    check("A","a-entry",84,false,10,1,aa.player)
    check("A","a-held-inside",144,false,10,1,aa.player)
    local exitPublication=j.published[identity.publication(aa.peer,a.epoch,anchor+184)]
    for offset=166,168 do
        local tick=anchor+offset
        local before=70+(offset-166)*10
        local lane,prior=j.commits[tick],j.commits[tick-1]
        local state=lane and lane.snapshot
        assert(state and lane.snapshotStatus=="observed" and state.bodyId==a.bodyId and
               state.owner==aa.player and state.contacts==1 and state.positionMm[1]==before+10 and
               lane.committedDirection==1 and lane.beforeXMm==before and lane.afterXMm==before+10 and
               lane.began==false and lane.ended==(offset==167) and lane.overlapping==(offset==166),
               "missing or incorrect paired sensor exit at +"..offset)
        local pub=j.published[identity.publication(aa.peer,a.epoch,tick)]
        local snapshot=pub and pub.state
        assert(snapshot and snapshot.bodyId==state.bodyId and snapshot.owner==state.owner and
               snapshot.contacts==state.contacts and snapshot.revision==state.revision and
               snapshot.positionMm[1]==state.positionMm[1] and snapshot.positionMm[2]==state.positionMm[2] and
               snapshot.positionMm[3]==state.positionMm[3] and prior and pub.sequence>aa.sequence and
               prior.sequence<pub.sequence and pub.sequence<lane.sequence and exitPublication and
               lane.sequence<exitPublication.sequence and lane.sequence<bb.sequence,
               "missing or unordered paired sensor publication at +"..offset)
    end
    local exit=check("A","a-exit",184,false,100,1,aa.player)
    assert(exit<bb.sequence,"B activated before original A exit")
    check("B","b-first-join",784,true,100,1,aa.player)
end
