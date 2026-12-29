-- In-memory replay of the closed, synthetic multiplayer records. Host journal,
-- launcher, worker logs and client observations stay separate through the join.
local function copy(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end

local function state(x,revision,contacts)
    return {bodyId=9,positionMm={x,0,0},owner=301,revision=revision,contacts=contacts}
end

local function same(a,b)
    return a and b and a.bodyId==b.bodyId and a.owner==b.owner and a.revision==b.revision
        and a.contacts==b.contacts and #a.positionMm==3 and #b.positionMm==3
        and a.positionMm[1]==b.positionMm[1] and a.positionMm[2]==b.positionMm[2] and a.positionMm[3]==b.positionMm[3]
end

local scopes={
    ["grants-restored"]="nativeHostOperation",["expired-generation"]="armedHostValidatorFixture",
    ["bad-second-command"]="armedHostValidatorFixture",["bad-worker-reply"]="armedHostValidatorFixture",
    ["worker-interrupted"]="armedOwnedWorkerLoss",["fresh-worker-control"]="recoveryReady"
}

local function control(name,i,tick,incarnation,digest)
    local file="connection-evidence/control-"..i..".json"
    return {name=name,scope=scopes[name],role="Host",attempt=1,process=101,serverPid=201,
        workerIncarnation=incarnation,receiptPath=file,receiptSha256=digest,evidenceId=file.."@"..digest,
        nativeEvidenceId="host-control-201-"..i.."-"..tick,tick=tick,notBeforeTick=tick,
        beforeTick=tick+1,requestOrdinal=i}
end

local function controls(f)
    local found={}
    for i,step in ipairs(f.steps) do
        local c=f.controls[i]
        if not c or not scopes[step.name] or found[step.name] or c.name~=step.name then
            return "Missing, duplicate or unrelated planned native control receipt"
        end
        local file="connection-evidence/control-"..i..".json"
        if c.receiptPath~=file or #c.receiptSha256~=64 or not c.receiptSha256:match("^[0-9A-F]+$")
            or c.evidenceId~=file.."@"..c.receiptSha256 then return "Bound native control receipt pointer differs" end
        if c.scope~=scopes[step.name] or c.nativeEvidenceId~="host-control-"..f.host.pid.."-"..i.."-"..c.tick
            or c.role~="Host" or c.attempt~=f.host.attempt or c.process~=f.host.identity or c.serverPid~=f.host.pid
            or c.requestOrdinal~=i or c.beforeTick~=step.beforeTick or c.notBeforeTick<=0 or c.tick<c.notBeforeTick
            or c.tick>=c.beforeTick or c.beforeTick>f.ticks[step.name] then return "Bound native control receipt differs" end
        found[c.name]=c
    end
    if #f.controls~=#f.steps then return "Unrelated native control receipt" end
    return nil,found
end

local function native_fixture(change)
    local f={host={identity=101,pid=201,attempt=1},steps={},controls={},ticks={},lane={},observed={},published={},
        hostCues={},clientCues={},worker={
            ["3/18"]={tick=5,sequence=30,outcome="reply",incarnation=3,returnedRequestId=18,returnedIncarnation=3},
            ["3/19"]={tick=7,sequence=35,outcome="reply",incarnation=3,returnedRequestId=19,returnedIncarnation=3}},
        lines={
            "host_validator_fixture control=expired-generation tick=3 target=3 sequence=28 refusal=Some(Stale)",
            "host_validator_fixture control=bad-second-command tick=5 request=18 refusal=Reply unchanged=true",
            "host_validator_fixture control=bad-worker-reply tick=7 request=19 refusal=Reply unchanged=true"}}
    for tick=2,8 do
        f.lane[tick]={snapshot=state(25,4,2),beforeXMm=25,afterXMm=25}
        f.observed[tick]=state(25,4,2)
        f.published["71/11/"..tick]=state(25,4,2)
    end
    for i,name in ipairs({"grants-restored","expired-generation","bad-second-command","bad-worker-reply"}) do
        f.steps[i]={name=name,beforeTick=2*i}
        f.ticks[name]=2*i
        f.controls[i]=control(name,i,2*i-1,3,string.rep("A",64))
    end
    local key,value=change[1],change[2]
    if key=="serverPid" or key=="scope" then f.controls[2][key]=value
    elseif key=="lines" and value=="none" then f.lines={}
    elseif key=="lines" and value=="duplicate" then f.lines[4]=f.lines[3]
    elseif key=="revision" then f.lane[7].snapshot.revision=value
    elseif key=="contacts" then f.observed[8].contacts=value
    elseif key=="unchanged" then f.lines[3]=f.lines[3]:gsub("unchanged=true","unchanged="..tostring(value))
    elseif key=="request" then f.lines[3]=f.lines[3]:gsub("request=19","request="..string.format("%d",value))
    else assert(not key,"unknown native control edit") end
    return f
end

local function native(f)
    local reason,bound=controls(f)
    if reason then return reason end
    local observed,seen={},{}
    for lineNumber,line in ipairs(f.lines) do
        local name,tick,target,seq=line:match("^host_validator_fixture control=(expired%-generation) tick=([1-9]%d*) target=([1-9]%d*) sequence=([1-9]%d*) refusal=Some%(Stale%)$")
        local request
        if not name then
            name,tick,request=line:match("^host_validator_fixture control=([a-z%-]+) tick=([1-9]%d*) request=([1-9]%d*) refusal=Reply unchanged=true$")
            if name~="bad-second-command" and name~="bad-worker-reply" then
                return "unconfirmed host validator fixture rejection"
            end
        end
        local c=bound[name]
        local identity=request and ("worker/"..request) or (name.."/"..seq)
        tick,target=tonumber(tick),tonumber(target)
        if not c or seen[identity] or tick<c.tick or tick>f.ticks[name]
            or (target and (target<c.notBeforeTick or target>f.ticks[name])) then
            return "Duplicate or out-of-window"
        end
        seen[identity]=true
        local record={line=lineNumber,control=name,tick=tick,targetTick=target,inputSequence=tonumber(seq),
                      requestId=tonumber(request),refusal=request and "Reply" or "Stale"}
        if request then
            local reply=f.worker[c.workerIncarnation.."/"..request]
            if not reply or reply.tick~=tick or reply.outcome~="reply" or reply.returnedRequestId~=record.requestId
                or reply.incarnation~=c.workerIncarnation or reply.returnedIncarnation~=reply.incarnation then
                return "lacks its ordinary worker exchange counterpart"
            end
            record.workerExchangeSequence=reply.sequence
        end
        observed[name]=observed[name] or {}
        table.insert(observed[name],record)
    end
    local result,prior={},nil
    for i,step in ipairs(f.steps) do
        local name,tick=step.name,f.ticks[step.name]
        local rows,c=observed[name],bound[name]
        result[i]={control=name,scope=c.scope,receiptSha256=c.receiptSha256,hostProcess=f.host.identity,
                   receiptOrdinal=c.requestOrdinal,armedTick=c.tick,observations=rows or {}}
        if bound[name].scope=="armedHostValidatorFixture" then
            if not rows or not prior then return "Missing actual host validator fixture outcome" end
            for _,row in ipairs(rows) do
                if row.tick<=prior or (row.targetTick and row.targetTick<=prior) then
                    return "Host validator fixture precedes its observed baseline"
                end
            end
            local reference=f.lane[prior].snapshot
            for t=prior+1,tick do
                local lane=f.lane[t]
                if not lane or not lane.beforeXMm or lane.beforeXMm~=lane.afterXMm or not same(reference,lane.snapshot) then
                    return "Authority changed"
                end
                if f.hostCues[t] or f.clientCues[t] then return "Unexpected cue during validator rejection" end
            end
            for _,t in ipairs({prior,tick}) do
                if not same(reference,f.published["71/11/"..t]) or not same(reference,f.observed[t]) then return "Recipient disagrees" end
            end
        end
        prior=tick
    end
    assert(#result==4 and #result[1].observations==0 and result[2].observations[1].inputSequence==28
        and result[3].observations[1].workerExchangeSequence==30 and result[4].observations[1].requestId==19
        and f.worker["3/19"].outcome=="reply","native observation changed the ordinary wire outcome")
    return nil,result
end

local roles={"A","B","BClean","BCrash"}
local epochs={11,21,22,23}
local attempts={1,1,2,3}
local function add(f,row)
    row.sequence=#f.rows+1
    f.rows[row.sequence]=row
    return row.sequence
end

local function fixture(interrupted,expiry)
    local f={host={identity=101,pid=201,attempt=1,trace="host.trace.jsonl"},clients={},records={},phases={},samples={},
        run="capture-1",session=77,receipt={result="pass",exitCode=0,run="capture-1",layer="launcher-collection"},
        rows={},timing={1,2,3,4},logs={},workers={},steps={},controls={},ticks={},signals={}}
    local final=expiry and 8 or 4
    local names={"initial","joined",interrupted and "worker-interrupted" or "clean",interrupted and "fresh-worker-control" or "crash"}
    for i,role in ipairs(roles) do
        local epoch=epochs[i]
        local record={role=role,attempt=attempts[i],identity=101+i,pid=201+i,stop=i==3 and "Crash" or "Clean",exit=i==3 and 1 or 0}
        f.records[role]=record
        local tick=i==4 and final or i
        local x=interrupted and i==3 and 20 or 10*i
        local client={process=record.identity,run=77,session=77,epoch=epoch,baseline=tick,view=tick,
                      snapshots={[tick]=state(x,i,1)},cues={}}
        f.clients[role]=client
        local admission={kind="admittedPeer",epoch=epoch,peer=400+i,player=i==1 and 301 or 302}
        if expiry and i==4 then admission.tick=8; f.fresh=admission else add(f,admission) end
        local name=names[i]
        f.samples[i]=name
        f.signals[name]={role=role,kind="FirstBaseline",byTick=tick,to=i==1 and {"A"} or {"A",role}}
        f.phases[name]={process=record.identity,role=role,attempt=record.attempt,line=1,tick=tick,epoch=epoch}
    end
    local a=f.clients.A
    a.snapshots[2],a.snapshots[3],a.snapshots[final]=state(20,2,1),state(interrupted and 20 or 30,3,1),state(40,4,1)
    a.cues={{id="201",tick=2,epoch=11,through=2}}
    f.signals.joined={role="Host",kind="ConfirmedTick",tick=2,to={"A","B"}}
    f.phases.joined={role="Host",attempt=1,process=101,tick=2,line=3}
    for tick=1,final do
        local stationary=expiry and tick>=4 and tick<8
        local n=tick==final and 4 or (stationary and 3 or tick)
        local x=interrupted and n==3 and 20 or 10*n
        local snapshot=state(x,n,1)
        local request=tick==2 and 17 or (tick==3 and interrupted and 18 or (tick==final and 19 or nil))
        if tick==8 then add(f,f.fresh) end
        add(f,{kind="laneCommit",tick=tick,snapshot=snapshot,snapshotStatus="observed",requestId=request,
            beforeXMm=(stationary or (interrupted and tick==3)) and x or x-10,afterXMm=x})
        if tick==5 then
            f.retired={kind="retiredPeer",peer=403,epoch=22,player=302,tick=5,reason="timeout",timeoutSeconds=10,idleMilliseconds=10000}
            add(f,f.retired)
        end
        if not stationary or tick==7 then add(f,{kind="publishState",tick=tick,peer=401,epoch=11,state=copy(snapshot)}) end
        if not stationary and tick>1 then add(f,{kind="publishState",tick=tick,peer=400+n,epoch=epochs[n],state=copy(snapshot)}) end
    end
    add(f,{kind="committedCue",tick=2,id=201})
    for _,inc in ipairs({1,3}) do
        local pid=210+inc
        f.workers[inc]={pid=pid,identity=110+inc,hostPid=201,exit=0}
        f.logs[inc]={completion={incarnation=inc,pid=pid,sequence=1,requestTick=inc,requestId=tostring(16+inc),outcome="reply"},
            footer={complete=true,incarnation=inc,pid=pid,attempted=1,written=1,dropped=0}}
    end
    add(f,{kind="workerReady",incarnation=1,workerPid=211})
    add(f,{kind="worker",tick=2,requestTick=1,requestId=17,incarnation=1,workerPid=211,outcome="reply",returnedRequestId=17,returnedIncarnation=1})
    if interrupted then
        f.workers[1].stop,f.workers[1].exit,f.logs[1].footer="deliberate-interruption",9,nil
        f.controls={{name="worker-interrupted",tick=3,evidenceId="stop-observed"}}
        f.loss={process=111,hostProcess=101,pid=211,controlTick=3,evidenceId="stop-observed",incarnation=1,
            authorityLog="host.trace.jsonl.authority.jsonl",requestId=18,requestTick=3,replacementIncarnation=3,replacementProcess=113}
        f.legacy={runId="capture-1",sessionId=77,authorityProcess=101,workerPid=211,incarnation=1,requestId=18,
                  tick=3,exitCode=9,evidenceId="stop-observed"}
        f.loss.lostSequence=add(f,{kind="workerLost",incarnation=1,workerPid=211,failure={kind="exited",exitCode=9}})
        f.loss.exchangeSequence=add(f,{kind="worker",tick=3,requestTick=3,requestId=18,incarnation=1,workerPid=211,outcome="unavailable"})
        f.loss.qualificationSequence=add(f,{kind="workerQualification",tick=3,requestId=18,requestedIncarnation=1,incarnation=1,workerPid=211,outcome="exited"})
    else add(f,{kind="workerShutdown",incarnation=1,workerPid=211,clean=true}) end
    local ready=add(f,{kind="workerReady",incarnation=3,workerPid=213,recoveryNs=1000})
    if interrupted then add(f,{kind="worker",tick=4,requestTick=4,requestId=20,incarnation=3,workerPid=213,outcome="unavailable"}) end
    local recovered=add(f,{kind="worker",tick=final,requestTick=3,requestId=19,incarnation=3,workerPid=213,outcome="reply",returnedRequestId=19,returnedIncarnation=3})
    local shutdown=add(f,{kind="workerShutdown",incarnation=3,workerPid=213,clean=true})
    if interrupted then
        f.loss.replacementSequence,f.loss.recoveredExchangeSequence,f.loss.replacementShutdownSequence=ready,recovered,shutdown
    end
    add(f,{kind="hostStop",tick=final,appExitCode=0,sessionClosed=true,endpointStopped=true,workerShutdown=true})
    f.footer={complete=true,lastTick=final,stopComplete=true,incompleteTicks=0,droppedRecords=0,workerTelemetryDrops=0}
    if expiry then
        f.records.BClean.crashObservedTick,f.records.BClean.verdict=4,"crash-exit"
        f.expiry={reason="timeout",runId="capture-1",sessionId=77,authorityProcess=101,clientProcess=104,peer=403,epoch=22,
            timeoutSeconds=10,tick=5,evidenceId="fixture-timeout"}
        f.timing[5],a.snapshots[7]=7,state(30,3,1)
        f.signals.away={kind="ConfirmedTickAfterPeerExpiry",role="Host",tick=7,to={"A"},timeout=10,beforeTick=6}
        table.insert(f.samples,4,"away")
        local p=copy(f.retired)
        p.role,p.process,p.attempt,p.beforeTick,p.crashObservedTick="BClean",104,2,6,4
        p.admissionSequence,p.firstAdmissionSequence,p.firstEpoch=3,2,21
        f.phases.away={role="Host",attempt=1,process=101,tick=7,line=6,peerRetirement=p}
    end
    return f
end

local function mutate(f,change)
    local key,value=change[1],change[2]
    local rows,old,loss=f.rows,f.retired,f.loss
    local phase=old and f.phases.away.peerRetirement
    local q=loss and rows[loss.qualificationSequence]
    local log=f.logs[3]
    if key=="observed" then f.clients.BClean.snapshots[value].positionMm[1]=change[3]
    elseif key=="replay" then f.clients.BClean.cues={{id=tostring(math.floor(value)),tick=2,epoch=22,through=3}}
    elseif key=="collection" then f.receipt.result=value
    elseif key=="stop" then f.footer.stopComplete=value
    elseif key=="view" then f.clients.BCrash.view=nil
    elseif key=="process" then f.phases.clean.process=value
    elseif key=="pid" then log.completion.pid,log.footer.pid=value,value
    elseif key=="requestTick" then log.completion.requestTick=value
    elseif key=="footer" then log.footer=nil
    elseif key=="fresh" then log.completion.outcome=value
    elseif key=="prefix" then f.logs[1].completion.outcome=value
    elseif key=="prefixSequence" then f.logs[1].completion.sequence=value
    elseif key=="recovery" then loss.recoveredExchangeSequence=loss.replacementSequence+1
    elseif key=="exit" then f.workers[1].exit=value
    elseif key=="interruption" then f.loss=nil
    elseif key=="qualification" and value=="missing" then table.remove(rows,loss.qualificationSequence)
    elseif key=="qualification" and value=="extra" then
        table.insert(rows,#rows,{kind="workerQualification",tick=3,requestId=18,requestedIncarnation=1,incarnation=1,workerPid=211,outcome="exited"})
    elseif key=="qualificationTick" then q.tick=value
    elseif key=="qualificationExit" then q.exitCode=value
    elseif key=="requestedIncarnation" then q.requestedIncarnation=value
    elseif key=="refusal" then q.outcome,q.refusal,q.exitCode="refused",value,9
    elseif key=="sidecar-only" then
        f.legacy=nil
        for i,name in ipairs({"worker-interrupted","fresh-worker-control"}) do
            f.steps[i]={name=name,beforeTick=i+2}
            f.controls[i]=control(name,i,i+1,2*i-1,string.rep("B",64))
        end
        loss.controlTick,loss.evidenceId=2,f.controls[1].evidenceId
    elseif key=="requiresExpiry" then
        f.signals.crash={kind="ConfirmedTickAfterPeerExpiry",role="Host",tick=4,to={"A","BCrash"},beforeTick=4,timeout=10}
        f.phases.crash={role="Host",attempt=1,process=101,tick=4,line=5}
    elseif key=="retiredTick" then old.tick,f.expiry.tick=value,value
    elseif key=="receipt" then f.expiry=nil
    elseif key=="receiptTick" then f.expiry.tick=value
    elseif key=="phaseIdle" then phase.idleMilliseconds=value
    elseif key=="firstAdmission" then phase.firstAdmissionSequence=value
    elseif key=="firstA" then f.records.A.admissionSequence=value
    elseif key=="reason" or key=="kind" then old[key]=value
    elseif key=="idle" then
        if value=="missing" then old.idleMilliseconds=nil else old.idleMilliseconds=value end
    elseif key=="retirement" and value=="missing" then table.remove(rows,old.sequence)
    elseif key=="retirement" and value=="duplicate" then table.insert(rows,old.sequence+1,copy(old))
    elseif key=="retirement" and value=="early" then table.insert(rows,1,table.remove(rows,old.sequence))
    elseif key=="priorRetirement" then
        table.insert(rows,old.sequence,{kind="retiredPeer",epoch=21,peer=402,player=302,tick=4,reason="unknown",timeoutSeconds=10})
    elseif key=="admitFresh" then table.insert(rows,old.sequence,table.remove(rows,f.fresh.sequence))
    elseif key=="order" and value=="late-a" then rows[1],rows[2]=rows[2],rows[1]; phase.firstAdmissionSequence=1
    elseif key=="order" and value=="reverse-b" then
        rows[2],rows[3]=rows[3],rows[2]
        phase.admissionSequence,phase.firstAdmissionSequence=2,3
    elseif key=="samples" and value=="omit" then
        f.mode="Full"
        f.signals.away,f.phases.away=nil,nil
        table.remove(f.samples,4)
    elseif key=="samples" or key=="predicate" then
        local name="b-crash-away"
        f.samples[4],f.signals[name],f.phases[name]=name,f.signals.away,f.phases.away
        f.phases.away=nil
        if value~="alias" then f.signals.away=nil end
        if value=="duplicate" then table.insert(f.samples,name)
        elseif value=="ConfirmedTick" then
            f.signals[name].kind,f.expiry=value,nil
            table.remove(rows,old.sequence)
        end
    else assert(not key,"unknown replay edit "..tostring(key)) end
    for i,row in ipairs(rows) do row.sequence=i end
    f.footer.attempted,f.footer.written=#rows,#rows
end

local function index_host(f)
    local ft=f.footer
    if not ft.complete or not ft.stopComplete or ft.incompleteTicks~=0 or ft.workerTelemetryDrops~=0 then
        return "Missing complete authority footer"
    end
    if ft.attempted~=#f.rows or ft.written~=#f.rows or ft.droppedRecords~=0 then return "Incomplete producer accounting" end
    local h={lane={},admitted={},retired={},published={},events={},workerReady={},workerShutdown={},workerLost={},qualifications={},cues={}}
    for i,r in ipairs(f.rows) do
        if r.sequence~=i then return "Missing or repeated producer sequence" end
        local k=r.kind
        if k=="laneCommit" then
            if r.tick~=#h.lane+1 or r.snapshotStatus~="observed" or not r.snapshot then return "Missing consecutive authority commit" end
            h.lane[r.tick]=r
        elseif k=="admittedPeer" then
            if h.admitted[r.epoch] then return "Repeated admission" end
            h.admitted[r.epoch]=r
        elseif k=="retiredPeer" then
            local a=h.admitted[r.epoch]
            if not a or h.retired[r.epoch] or a.peer~=r.peer or a.player~=r.player then return "repeated or out-of-order native retirement" end
            h.retired[r.epoch]=r
        elseif k=="publishState" then
            local key=r.peer.."/"..r.epoch.."/"..r.tick
            if h.published[key] then return "Duplicate state publication" end
            h.published[key]=r.state
        elseif k=="committedCue" then table.insert(h.cues,r)
        elseif k=="worker" then
            local key=r.incarnation.."/"..r.requestId
            if h.events[key] then return "Duplicate host worker link" end
            h.events[key]=r
        elseif k=="workerQualification" then table.insert(h.qualifications,r)
        elseif k=="workerReady" or k=="workerShutdown" or k=="workerLost" then
            if h[k][r.incarnation] then return "Duplicate worker lifecycle observation" end
            h[k][r.incarnation]=r
        elseif k=="hostStop" then
            if i~=#f.rows or r.tick~=ft.lastTick or r.appExitCode~=0 or not r.sessionClosed or not r.endpointStopped or not r.workerShutdown then
                return "Missing complete authority stop observation"
            end
        else return "Unknown authority observation kind" end
    end
    if #h.lane~=ft.lastTick or f.rows[#f.rows].kind~="hostStop" then return "Authority final committed tick mismatch" end
    return nil,h
end

local function timeout(f,h,signal,p,lastClean)
    local proof,record=f.expiry,f.records.BClean
    local a,b,old,fresh=h.admitted[11],h.admitted[21],h.admitted[22],h.admitted[23]
    if not proof or proof.runId~=f.run or proof.sessionId~=f.session or proof.authorityProcess~=f.host.identity
        or proof.clientProcess~=record.identity or proof.peer~=old.peer or proof.epoch~=old.epoch or proof.reason~="timeout"
        or proof.timeoutSeconds~=signal.timeout or proof.tick<=lastClean or proof.tick>=signal.beforeTick
        or signal.beforeTick>=p.tick or not h.lane[proof.tick] then return "Missing observed old-peer expiry" end
    local lost,prior=h.retired[old.epoch],h.retired[b.epoch]
    if a.sequence>=b.sequence or b.sequence>=old.sequence or b.player~=old.player or b.peer==old.peer
        or (f.records.A.admissionSequence and f.records.A.admissionSequence~=a.sequence)
        or (prior and prior.sequence>=old.sequence) then return "native admission or prior retirement order" end
    if not lost or record.verdict~="crash-exit" or record.crashObservedTick<lastClean or signal.timeout~=10
        or lost.reason~="timeout" or lost.timeoutSeconds~=signal.timeout or not lost.idleMilliseconds
        or lost.idleMilliseconds<1000*signal.timeout or lost.tick<=record.crashObservedTick or lost.tick~=proof.tick
        or lost.sequence>=fresh.sequence or fresh.peer==old.peer or fresh.player~=old.player
        or lost.tick>=f.clients.BCrash.baseline or fresh.tick<lost.tick or fresh.tick>f.clients.BCrash.baseline then
        return "authoritative B:2 timeout"
    end
    local observed=p.peerRetirement
    if not observed or observed.role~="BClean" or observed.attempt~=2 or observed.process~=record.identity
        or observed.crashObservedTick~=record.crashObservedTick or observed.admissionSequence~=old.sequence
        or observed.firstAdmissionSequence~=b.sequence or observed.firstEpoch~=b.epoch or observed.beforeTick~=signal.beforeTick then
        return "phase lacks the matched retirement"
    end
    for _,k in ipairs({"peer","player","epoch","sequence","tick","timeoutSeconds","idleMilliseconds","reason"}) do
        if observed[k]~=lost[k] then return "phase disagrees with native retirement" end
    end
    for i=lastClean+1,signal.beforeTick-1 do
        local lane=h.lane[i]
        if lane.snapshot.owner==a.player and lane.beforeXMm~=lane.afterXMm then return "Unexpected A movement before expiry" end
    end
end

local function checkpoints(f,h)
    local out={authority={},recipients={},views={},worker={},prefix={}}
    for i,role in ipairs(roles) do
        local rec,c=f.records[role],f.clients[role]
        local ad=h.admitted[c.epoch]
        if not ad or rec.identity~=c.process or c.session~=f.session or c.run~=77 or rec.attempt~=attempts[i]
            or (i>1 and ad.player~=h.admitted[21].player) then return "Client capture identity mismatch" end
        if not c.view or not c.snapshots[c.view] then return "Missing client movement view" end
        out.views[i]=c.view
        c.projected,c.offset={},1
    end
    local canonical="b-crash-away"
    if f.mode=="Full" or f.signals[canonical] or f.phases[canonical] then
        local samples,predicates=0,0
        for _,name in ipairs(f.samples) do if name==canonical then samples=samples+1 end end
        for _,s in pairs(f.signals) do if s.kind=="ConfirmedTickAfterPeerExpiry" then predicates=predicates+1 end end
        if samples~=1 or predicates~=1 or not f.phases[canonical] or not f.signals[canonical]
            or f.signals[canonical].kind~="ConfirmedTickAfterPeerExpiry" then return "canonical Full crash-away expiry" end
    end
    local last,lastClean=0,0
    for i,name in ipairs(f.samples) do
        local s,p=f.signals[name],f.phases[name]
        local rec=s.role=="Host" and f.host or f.records[s.role]
        if not p or p.process~=rec.identity or p.role~=s.role or p.attempt~=rec.attempt then
            return "mismatched observed scenario checkpoint"
        end
        local tick=p.tick
        if tick<=last or not h.lane[tick] then return "Missing exact committed checkpoint" end
        if s.kind=="FirstBaseline" then
            local c=f.clients[p.role]
            if c.epoch~=p.epoch or tick~=c.baseline or p.line~=1 or tick>s.byTick then return "Checkpoint differs from first baseline" end
        elseif tick~=s.tick or f.timing[p.line-1]~=tick then return "Checkpoint differs from Host timing" end
        if s.kind=="ConfirmedTickAfterPeerExpiry" then
            local reason=timeout(f,h,s,p,lastClean)
            if reason then return reason end
        end
        f.ticks[name]=tick
        local authority=copy(h.lane[tick].snapshot)
        authority.tick,authority.cueIds=tick,{}
        for _,cue in ipairs(h.cues) do
            if cue.tick>last and cue.tick<=tick then table.insert(authority.cueIds,tostring(cue.id)) end
        end
        out.authority[i]=authority
        for _,role in ipairs(s.to) do
            local c=f.clients[role]
            local a=h.admitted[c.epoch]
            if not c.snapshots[tick] or not h.published[a.peer.."/"..a.epoch.."/"..tick] then
                return "Missing exact client checkpoint or host publication"
            end
            -- Keep disagreement and replay visible to the downstream comparison.
            local recipient=copy(c.snapshots[tick])
            recipient.epoch,recipient.process,recipient.cueIds=f.records[role].attempt,tostring(c.process),{}
            while c.cues[c.offset] and c.cues[c.offset].through<=tick do
                local cue=c.cues[c.offset]
                if cue.epoch~=c.epoch or cue.tick>cue.through then return "Malformed or uncorrelated client cue" end
                table.insert(recipient.cueIds,cue.id)
                c.offset=c.offset+1
            end
            table.insert(c.projected,recipient)
            if role=="BClean" then lastClean=tick end
        end
        last=tick
    end
    for _,role in ipairs(roles) do
        local c=f.clients[role]
        if c.cues[c.offset] and c.cues[c.offset].through<=last then return "Unassigned client cue" end
        for _,r in ipairs(c.projected) do table.insert(out.recipients,r) end
    end
    return nil,out
end

local function qualification(f,h,out)
    local loss=f.loss
    if not loss or loss.hostProcess~=f.host.identity or loss.authorityLog~=f.host.trace..".authority.jsonl"
        or not f.ticks["worker-interrupted"] or not f.ticks["fresh-worker-control"] then
        return "launcher worker interruption receipt"
    end
    if #h.qualifications~=1 then return "Missing or unrelated worker qualification" end
    local q=h.qualifications[1]
    if q.sequence~=loss.qualificationSequence or q.outcome~="exited" or q.refusal or q.failure or q.osErrorKind
        or q.workerPid~=loss.pid or q.incarnation~=loss.incarnation or q.requestedIncarnation~=q.incarnation
        or q.tick~=loss.requestTick or q.requestId~=loss.requestId or q.tick<loss.controlTick then
        return "does not confirm the selected owned exchange"
    end
    local old,new=f.workers[loss.incarnation],f.workers[loss.replacementIncarnation]
    if not old or old.identity~=loss.process or old.pid~=q.workerPid or old.hostPid~=f.host.pid or old.stop~="deliberate-interruption"
        or type(old.exit)~="number" or old.exit%1~=0 or old.exit==0 or (q.exitCode and q.exitCode~=old.exit) then
        return "matching actual child exit"
    end
    local lost,start=h.workerLost[q.incarnation],h.workerReady[q.incarnation]
    local ready,stop=h.workerReady[loss.replacementIncarnation],h.workerShutdown[loss.replacementIncarnation]
    if not start or start.workerPid~=q.workerPid or start.sequence>=q.sequence or not lost or start.sequence>=lost.sequence
        or lost.sequence~=loss.lostSequence or lost.workerPid~=q.workerPid or lost.failure.kind~="exited"
        or (lost.failure.exitCode and lost.failure.exitCode~=old.exit) or loss.replacementIncarnation<=q.incarnation
        or not new or new.identity~=loss.replacementProcess
        or new.pid==q.workerPid or new.hostPid~=f.host.pid or not ready or ready.sequence<=lost.sequence
        or ready.sequence~=loss.replacementSequence or ready.workerPid~=new.pid or not stop or stop.sequence~=loss.replacementShutdownSequence
        or stop.workerPid~=new.pid or not stop.clean or ready.sequence>=loss.recoveredExchangeSequence
        or stop.sequence<=loss.recoveredExchangeSequence then return "loss or replacement lifecycle differs from sidecar" end
    local exchange=h.events[q.incarnation.."/"..q.requestId]
    local lane=h.lane[q.tick]
    local nonreply=exchange and (exchange.outcome=="unavailable" or exchange.outcome=="expired"
        or (exchange.outcome=="fault" and exchange.failure and exchange.failure.kind=="exited"
            and (not exchange.failure.exitCode or exchange.failure.exitCode==old.exit)))
    if not nonreply or exchange.sequence~=loss.exchangeSequence or exchange.workerPid~=q.workerPid or exchange.sequence<=start.sequence
        or exchange.requestTick~=q.tick or exchange.tick~=q.tick or exchange.tick>f.ticks["worker-interrupted"]
        or exchange.returnedRequestId or exchange.returnedIncarnation or not lane or not lane.beforeXMm
        or lane.beforeXMm~=lane.afterXMm then return "Interrupted exchange differs from sidecar" end
    local arm=f.controls[1]
    if not arm or arm.name~="worker-interrupted" or arm.tick~=loss.controlTick or arm.evidenceId~=loss.evidenceId then
        return "Worker interruption differs from armed operation"
    end
    if #f.steps>0 then
        local reason,joined=controls(f)
        if reason then return reason end
        if arm.workerIncarnation~=q.incarnation or joined["fresh-worker-control"].workerIncarnation~=loss.replacementIncarnation then
            return "Worker qualification differs from native receipts"
        end
        out.controls=f.controls
    elseif not f.legacy or f.legacy.runId~=f.run or f.legacy.sessionId~=f.session or f.legacy.authorityProcess~=f.host.identity
        or f.legacy.workerPid~=q.workerPid or f.legacy.incarnation~=q.incarnation or f.legacy.requestId~=q.requestId
        or f.legacy.tick~=loss.controlTick or f.legacy.exitCode~=old.exit or f.legacy.evidenceId~=loss.evidenceId then
        return "Interrupted worker receipt differs from native exit"
    end
    out.qualificationSequence=q.sequence
end

local function workers(f,h,out)
    local loss=f.loss
    if f.ticks["worker-interrupted"] or loss or f.legacy then
        local reason=qualification(f,h,out)
        if reason then return reason end
    elseif #h.qualifications>0 then return "Unrelated worker qualification observation" end
    local matched={}
    for _,inc in ipairs({1,3}) do
        local process,log,start,stop=f.workers[inc],f.logs[inc],h.workerReady[inc],h.workerShutdown[inc]
        local footer,row=log.footer,log.completion
        local terminal=footer or row
        if terminal.pid~=process.pid or terminal.incarnation~=inc or not start or start.workerPid~=terminal.pid
            or process.hostPid~=f.host.pid then return "worker identity mismatch" end
        local interrupted=loss and inc==loss.incarnation
        if interrupted then
            if footer or stop or not h.workerLost[inc] then return "Conflicting interrupted terminal evidence" end
            out.terminalRecordPresent=footer~=nil
        elseif not footer or not footer.complete or footer.attempted~=1 or footer.written~=1 or footer.dropped~=0
            or process.exit~=0 or not stop or not stop.clean or stop.workerPid~=process.pid or stop.sequence<=start.sequence
            or h.workerLost[inc] then return "Missing complete worker footer" end
        if row.sequence~=1 or row.pid~=process.pid or row.incarnation~=inc then return "Worker completion producer identity mismatch" end
        local key=inc.."/"..row.requestId
        local event=h.events[key]
        if not event or event.requestTick~=row.requestTick or event.workerPid~=process.pid or event.sequence<=start.sequence
            or (stop and event.sequence>=stop.sequence) then return "tick correlation mismatch" end
        matched[key]=true
        local lane=h.lane[event.tick]
        local committed=row.outcome=="reply" and event.outcome=="reply" and tostring(event.returnedRequestId)==row.requestId
            and event.returnedIncarnation==inc and lane and tostring(lane.requestId)==row.requestId and lane.beforeXMm~=lane.afterXMm
        local link={incarnation=inc,process=tostring(process.identity),hostTick=event.tick,requestId=row.requestId}
        if interrupted then
            if event.tick>=loss.requestTick or event.sequence>=loss.lostSequence or not committed then
                return "Unproven pre-interruption committed prefix"
            end
            table.insert(out.prefix,link)
            out.status="incomplete-prefix-only"
        else
            for _,checkpoint in ipairs(out.authority) do
                if checkpoint.tick>=event.tick then link.checkpoint=checkpoint.tick; break end
            end
            if not link.checkpoint then return "Worker incarnation lacks observed checkpoint" end
            if loss and inc==loss.replacementIncarnation and process.identity==loss.replacementProcess
                and event.sequence==loss.recoveredExchangeSequence and start.sequence>loss.lostSequence
                and event.tick>f.ticks["worker-interrupted"] and event.tick<=f.ticks["fresh-worker-control"] and committed then
                out.restart=link
            end
            table.insert(out.worker,link)
        end
    end
    if loss and (#out.prefix==0 or not out.restart) then return "fresh post-restart commit" end
    for key,event in pairs(h.events) do
        if event.outcome=="reply" and not matched[key] then return "Unmatched ordinary Host exchange" end
    end
end

local function replay(f)
    local receipt=f.receipt
    if receipt.run~=f.run or receipt.layer~="launcher-collection" or receipt.result~="pass" or receipt.exitCode~=0 then
        return "completed launcher collection"
    end
    local reason,h=index_host(f)
    if reason then return reason end
    local bad,out=checkpoints(f,h)
    if bad then return bad end
    local failure=workers(f,h,out)
    if failure then return failure end
    return nil,out
end

function check(ctx,row,spec,work)
    assert(ctx.name=="gameplay-trace" and row.id==spec.id and type(spec.change)=="table","invalid offline trace case")
    local reason,result,f
    if spec.reader=="control" then
        reason,result=native(native_fixture(spec.change))
    else
        assert(spec.reader=="worker" or spec.reader=="expiry","unknown observation reader")
        f=fixture(spec.interrupted,spec.reader=="expiry")
        mutate(f,spec.change)
        reason,result=replay(f)
    end
    if spec.expect~="pass" then
        assert(reason and reason==spec.expect,"expected "..spec.expect..", observed "..tostring(reason or "accepted"))
        return true
    end
    assert(not reason and result,tostring(reason or "missing replay result"))
    if spec.reader=="expiry" then
        assert(#result.authority==5 and result.authority[4].tick==7,"wrong timeout checkpoint")
    elseif spec.reader=="worker" then
        assert(#result.views==4 and #result.authority==4 and #result.recipients==7,"incomplete observation coverage")
        local b2,b3=result.recipients[6],result.recipients[7]
        assert(b2.process=="104" and b2.epoch==2 and b3.process=="105" and b3.epoch==3,"client attempts crossed")
        if spec.interrupted then
            assert(#result.worker==1 and result.worker[1].incarnation==3 and result.status=="incomplete-prefix-only"
                and result.terminalRecordPresent==false and #result.prefix==1 and result.prefix[1].requestId=="17"
                and result.restart.requestId=="19" and result.qualificationSequence==f.loss.qualificationSequence,"wrong recovery")
            if spec.change[1]=="sidecar-only" then
                assert(not f.legacy and #result.controls==2 and result.controls[1].scope=="armedOwnedWorkerLoss","sidecar evidence lost")
            end
        else
            local replacement=result.worker[2]
            assert(#result.worker==2 and replacement.incarnation==3 and replacement.process=="113" and replacement.hostTick==4
                and result.recipients[2].cueIds[1]=="201" and #result.recipients[5].cueIds==0,"wrong sparse restart")
            if spec.change[1]=="observed" then
                assert(b2.positionMm[1]==-7 and result.authority[3].positionMm[1]==30,"independent disagreement lost")
            elseif spec.change[1]=="replay" then
                assert(#b2.cueIds==1 and b2.cueIds[1]=="201","baseline replay lost")
            end
        end
    end
    return true
end
