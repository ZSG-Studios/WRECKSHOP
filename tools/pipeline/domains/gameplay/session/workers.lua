local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- Read-only evidence join for live-normalize. All requests, lifecycle events and
-- observations below come from the supplied capture, never from a test fixture.
local null
local function empty(t)
    for _ in pairs(t) do return false end
    return true
end
local function missing(v) return v==nil or v==null end
local function integer(v,field,min,max)
    if not max and identity.wide(v) then return v end
    assert(type(v)=="number" and v%1==0 and v>=(min or 1) and (not max or v<=max)
           and (v<=9007199254740991 or (math.type and math.type(v)=="integer")),
           "Invalid observation integer for "..field)
    return v
end

local function positive(row,fields)
    for key in fields:gmatch("%S+") do integer(row[key],key) end
end

-- Avoid converting .NET process identities through floating point or exponent notation.
local function decimal(v)
    if identity.wide(v) then return identity.decimal(v) end
    if type(v)=="string" then return v end
    integer(v,"identity",0)
    local text=tostring(v)
    if text:match("^%d+$") then return text end
    assert(v<=9007199254740991,"Capture identity needs an exact integer decoder")
    return string.format("%.0f",v)
end

local function opaque(v,label)
    assert(type(v)=="string" and #v<=128 and v:match("^[a-zA-Z0-9][a-zA-Z0-9._%-]*$"),
           "Invalid opaque observation ID for "..label)
end

local function key(inc,id) return decimal(inc).."/"..decimal(id) end
local function publication(peer,epoch,tick) return key(peer,epoch).."/"..decimal(tick) end
local function insert_unique(t,k,v,message)
    assert(t[k]==nil,message)
    t[k]=v
end

local src=import("sources",{rootdir=os.scriptdir(),anonymous=true})
local function file_text(s,file,max)
    assert(not s.files[file],"Reused worker evidence source")
    local raw,pin=src.read(file,nil,false,max)
    s.files[file]=pin
    return (raw:gsub("^\239\187\191",""))
end

local function log_text(s,name)
    assert(type(name)=="string" and #name<=128 and name:match("^[a-zA-Z0-9][a-zA-Z0-9.%-]*$")
           and name:sub(-1)~=".","Expected an observation log basename")
    local text=file_text(s,path.join(s.logs,name),67108864)
    assert(text:sub(-1)=="\n","Incomplete observation log line")
    return text
end

local function lines(text,visit)
    local seq=0
    for line in text:gmatch("([^\n]*)\n") do
        seq=seq+1
        line=line:gsub("\r$","")
        assert(#line<=65536 and not line:find("\r",1,true),"Oversized or malformed observation line")
        visit(line,seq)
    end
end

local function receipt(ctx,s,name)
    if name==nil then return nil end
    assert(type(name)=="string" and name:find("%S") and not name:find("%z") and not name:find("$(",1,true),
        "Missing or malformed evidence receipt file")
    local file=path.absolute(name,ctx.root)
    local value=(s.decode or s.data.decode)(file_text(s,file,67108864),file)
    assert(s.data.is_object(value),"Expected an evidence receipt object")
    return value
end

-- Launcher process times are round-trip ISO UTC strings. Compare birth times
-- independently of trailing zeroes or an explicit ISO offset.
local function birth(record)
    local text=record.startedAt
    assert(type(text)=="string","Missing worker process birth identity")
    local year,month,day,hour,minute,second,tail=text:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)(.*)$")
    assert(tail,"Invalid launcher process birth timestamp")
    local fraction,zone=tail:match("^%.(%d+)(.*)$")
    if not zone then fraction,zone="",tail end
    local offset=0
    if zone~="Z" then
        local sign,h,m=zone:match("^([%+%-])(%d%d):(%d%d)$")
        assert(sign and tonumber(m)<60 and tonumber(h)*60+tonumber(m)<=840,"Invalid process birth timezone")
        offset=(sign=="-" and -1 or 1)*(tonumber(h)*60+tonumber(m))
    end
    year,month,day=tonumber(year),tonumber(month),tonumber(day)
    hour,minute,second=tonumber(hour),tonumber(minute),tonumber(second)
    local leap=year%4==0 and (year%100~=0 or year%400==0)
    local days={31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
    assert(year>0 and days[month] and day>=1 and day<=days[month] and hour<24 and minute<60 and second<60
        and #fraction<=7,"Invalid process birth time")
    local y=year-1
    local ordinal=365*y+math.floor(y/4)-math.floor(y/100)+math.floor(y/400)+day
    for i=1,month-1 do ordinal=ordinal+days[i] end
    return decimal(record.pid).."/"..decimal(((ordinal*24+hour)*60+minute-offset)*60+second).."."..fraction:gsub("0+$","")
end

local function processes(s)
    local births,ids,byPid,byId={},{},{},{}
    local function record(r)
        positive(r,"pid identity")
        insert_unique(births,birth(r),true,"Duplicate launcher process birth identity")
        insert_unique(ids,decimal(r.identity),true,"Process identities must be distinct")
    end
    for _,r in pairs(s.records) do record(r) end
    assert(s.data.is_array(s.launcher.workers) and #s.launcher.workers>0,"Missing worker processes")
    for _,r in ipairs(s.launcher.workers) do
        record(r)
        assert(r.role=="Worker" and r.hostPid==s.records.Host.pid and r.log=="worker.log" and not missing(r.exit),
               "Missing independently identified worker process exit")
        insert_unique(byPid,r.pid,r,"Duplicate worker PID")
        byId[r.identity]=r
    end
    return byPid,byId
end

function verify_launcher_processes(s)
    null=s.data.decode("null")
    processes(s)
end

local function validated(s,r)
    positive(r,"sequence tick requestId incarnation")
    integer(r.direction,"validated worker direction",-1,1)
    assert(type(r.contactAck)=="boolean" and r.contact~=nil,"Invalid validated worker contact acknowledgement shape")
    if not missing(r.contact) then
        assert(r.contactAck and s.data.is_object(r.contact),"Invalid validated worker contact lineage")
        positive(r.contact,"bodyId beginTick cueId")
        for k in pairs(r.contact) do
            assert(k=="bodyId" or k=="beginTick" or k=="cueId","Invalid validated worker contact lineage")
        end
        assert(r.contact.beginTick<r.tick,"Validated worker contact does not follow physical begin")
    end
    return {process=decimal(s.records.Host.identity),sourceSequence=r.sequence,tick=r.tick,requestId=r.requestId,
            incarnation=r.incarnation,direction=r.direction,contactAck=r.contactAck,contact=r.contact}
end

local function admissions(s,h,r)
    positive(r,"peer epoch player")
    if not missing(r.tick) then integer(r.tick,"native admission activation tick") end
    if r.kind=="admittedPeer" then
        if (not missing(s.plan.FullDisplay) or s.plan.D29Exercise=="FullDisplay") and missing(r.tick) then
            assert(not h.admitted[r.epoch],"Out-of-order native admission declaration")
            insert_unique(h.pending,r.epoch,r,"Repeated native admission declaration")
        else
            local pending=h.pending[r.epoch]
            assert(not pending or (pending.peer==r.peer and pending.player==r.player),"Unmatched native admission declaration")
            h.pending[r.epoch]=nil
            insert_unique(h.admitted,r.epoch,r,"Repeated native admission")
        end
    else
        integer(r.tick,"retired peer tick")
        integer(r.timeoutSeconds,"retired peer timeout",0)
        if not missing(r.idleMilliseconds) then integer(r.idleMilliseconds,"retired peer idle",0) end
        local a=h.admitted[r.epoch]
        assert((r.reason=="clean" or r.reason=="timeout" or r.reason=="replacement" or r.reason=="unknown")
            and a and a.peer==r.peer and a.player==r.player and (missing(a.tick) or a.tick<=r.tick),
            "Invalid, repeated or out-of-order native retirement")
        insert_unique(h.retired,r.epoch,r,"Repeated native retirement")
    end
end

local function index(s)
    local h={worker={},workerReady={},workerLost={},workerShutdown={},qualifications={},validated={},replies=s.data.array(),
             contacts={},cues={},cuePublications={},published={},lane={},retired={},admitted={},pending={},binding={},baseline={}}
    for i,r in ipairs(s.rows) do
        local kind=r.kind
        assert(r.sequence==i,"Missing or repeated producer sequence")
        if kind=="worker" then
            positive(r,"tick requestTick requestId incarnation")
            insert_unique(h.worker,key(r.incarnation,r.requestId),r,"Duplicate host worker link")
        elseif kind=="validatedWorkerReply" then
            local v=validated(s,r)
            insert_unique(h.validated,key(r.incarnation,r.requestId),v,"Duplicate validated worker reply")
            if not missing(v.contact) then insert_unique(h.contacts,v.contact.cueId,true,"Duplicate validated contact") end
            table.insert(h.replies,v)
        elseif kind=="workerReady" or kind=="workerLost" or kind=="workerShutdown" then
            integer(r.incarnation,"worker lifecycle incarnation")
            if kind~="workerLost" or not missing(r.workerPid) then integer(r.workerPid,"worker lifecycle PID") end
            insert_unique(h[kind],r.incarnation,r,"Duplicate worker lifecycle observation")
        elseif kind=="workerQualification" then table.insert(h.qualifications,r)
        elseif kind=="workerDisabled" then raise("Authority observed worker supervisor disabled")
        elseif kind=="admittedPeer" or kind=="retiredPeer" then admissions(s,h,r)
        elseif kind=="committedCue" then
            positive(r,"id tick")
            table.insert(h.cues,r)
        elseif kind=="publishCue" then table.insert(h.cuePublications,r)
        elseif kind=="publishState" then
            positive(r,"peer epoch tick")
            assert(not missing(r.state),"Missing state publication")
            insert_unique(h.published,publication(r.peer,r.epoch,r.tick),r.state,"Duplicate state publication")
        elseif kind=="laneCommit" then
            assert(r.tick==#h.lane+1 and r.snapshotStatus=="observed" and not missing(r.snapshot) and s.commits[r.tick],
                   "Missing consecutive authority commit or canonical snapshot")
            h.lane[r.tick]=r
        end
    end
    assert(empty(h.pending),"Unmatched native admission declaration")
    for k,v in pairs(h.validated) do
        local e=h.worker[k]
        assert(e and e.outcome=="reply" and e.tick==v.tick and e.returnedRequestId==v.requestId
            and e.returnedIncarnation==v.incarnation,"Validated worker reply lacks its matching host transport reply")
    end
    local used={}
    for _,role in ipairs({"A","B","BClean","BCrash"}) do
        local c=s.clients[role]
        local first
        for tick in pairs(c.snapshots) do if not first or tick<first then first=tick end end
        local snap=c.snapshots[first]
        local a=snap and h.admitted[snap.epoch]
        local peer=s.records[role].peer
        assert(a and not used[a.epoch] and (missing(peer) or peer==a.peer)
            and (not c.binding or (c.binding.epoch==a.epoch and c.binding.peer==a.peer and c.binding.player==a.player)),
            "Missing or ambiguous observed client admission")
        used[a.epoch],h.binding[role],h.baseline[role]=true,a,first
    end
    return h
end

local roles={["A:1"]="A",["B:1"]="B",["B:2"]="BClean",["B:3"]="BCrash"}
local function expiry(s,h,proof,p,cutoff,lastClean)
    local old,a,b,fresh=h.binding.BClean,h.binding.A,h.binding.B,h.binding.BCrash
    local record=s.records.BClean
    assert(proof and lastClean and proof.schemaVersion==1 and proof.kind=="peer-expired" and proof.reason=="timeout"
        and proof.runId==s.launcher.runId and proof.sessionId==s.launcher.sessionId and proof.authorityProcess==s.records.Host.identity
        and proof.clientProcess==record.identity and proof.peer==old.peer and proof.epoch==old.epoch and proof.timeoutSeconds==10
        and integer(proof.tick,"peer expiry tick")>lastClean and proof.tick<cutoff and cutoff<p.tick and h.lane[proof.tick],
        "Missing observed old-peer expiry before crash-away")
    opaque(proof.evidenceId,"peer expiry evidence")
    local crash=integer(record.crashObservedTick,"observed B:2 crash tick")
    local first,retired=h.retired[b.epoch],h.retired[old.epoch]
    local function ordinal(role,r)
        local expected=s.records[role].admissionSequence
        return missing(expected) or expected==r.sequence
    end
    assert(a.sequence<b.sequence and b.sequence<old.sequence and b.player==old.player and b.peer~=old.peer
        and (missing(a.tick) or missing(b.tick) or a.tick<=b.tick)
        and (missing(b.tick) or missing(old.tick) or b.tick<=old.tick)
        and ordinal("A",a) and ordinal("B",b) and ordinal("BClean",old)
        and (not first or (first.sequence<old.sequence and (missing(old.tick) or first.tick<=old.tick))),
        "Unexpected native admission or prior retirement order before B:2 timeout")
    assert(retired and record.stopDiagnostics and record.stopDiagnostics.verdict=="crash-exit"
        and crash>=lastClean and retired.reason=="timeout" and retired.timeoutSeconds==10
        and not missing(retired.idleMilliseconds) and retired.idleMilliseconds>=10000
        and retired.tick>crash and retired.tick==proof.tick and retired.sequence<fresh.sequence
        and fresh.peer~=old.peer and fresh.player==old.player and retired.tick<h.baseline.BCrash
        and (missing(fresh.tick) or (fresh.tick>=retired.tick and fresh.tick<=h.baseline.BCrash)),
        "Missing or mismatched authoritative B:2 timeout retirement and fresh activation")
    local observed=p.peerRetirement
    assert(s.data.is_object(observed) and observed.role=="BClean" and observed.attempt==2 and observed.process==record.identity
        and observed.crashObservedTick==crash and observed.admissionSequence==old.sequence and observed.firstAdmissionSequence==b.sequence
        and observed.firstEpoch==b.epoch and observed.beforeTick==cutoff,"Crash-away phase lacks the matched retirement observation")
    for _,field in ipairs({"peer","player","epoch","sequence","tick","timeoutSeconds","idleMilliseconds","reason"}) do
        assert(observed[field]==retired[field],"Crash-away phase disagrees with native retirement "..field)
    end
    for t=lastClean+1,cutoff-1 do
        local lane=h.lane[t]
        assert(lane and (lane.snapshot.owner~=a.player or lane.beforeXMm==lane.afterXMm),
               "Unexpected A movement before the post-expiry input target")
    end
end

local function checkpoints(ctx,s,h,proof)
    local dir=path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local file=path.join(dir,"compare/checkpoints.json")
    local pin=s.data.read(path.join(dir,"plan/pins.json")).OracleDigest
    assert(hash.sha256(file):lower()==pin,"Full checkpoint oracle changed")
    local samples=s.data.read(file)
    local canonical="b-crash-away"
    local signal=s.plan.Signals[canonical]
    local selector=signal and signal.RequiresPeerExpiry
    local count=0
    for _,v in pairs(s.plan.Signals) do if v.Kind=="ConfirmedTickAfterPeerExpiry" then count=count+1 end end
    assert((missing(s.launcher.mode) or s.launcher.mode=="Full") and (missing(s.receipt.mode) or s.receipt.mode=="Full")
        and #samples==25 and count==1 and selector and signal.Kind=="ConfirmedTickAfterPeerExpiry" and signal.SourceRole=="Host"
        and signal.Tick==s.launcher.anchorTick+3474 and selector.Player=="B" and selector.Attempt==2 and selector.ProcessRole=="BClean"
        and selector.TimeoutSeconds==10 and selector.BeforeTick==s.launcher.anchorTick+3440 and s.phases[canonical],
        "Missing, duplicate or mislabeled canonical Full crash-away expiry checkpoint")
    local ticks,last,lastClean={},0,nil
    for _,sample in ipairs(samples) do
        local name=sample.Id
        local phase,planned=s.phases[name],s.plan.Signals[name]
        local rec=phase and s.records[phase.role]
        assert(rec and planned and phase.role==planned.SourceRole and phase.process==rec.identity
            and phase.attempt==rec.attempt and phase.tick>last and h.lane[phase.tick] and not ticks[name],
            "Missing or mismatched observed scenario checkpoint")
        if planned.Kind=="FirstBaseline" then
            assert(phase.role~="Host" and planned.Attempt==phase.attempt and phase.tick<=planned.ByTick
                and phase.tick==h.baseline[phase.role],"Checkpoint does not select the observed first baseline")
        else
            assert((planned.Kind=="ConfirmedTick" or planned.Kind=="ConfirmedTickAfterPeerExpiry") and phase.tick==planned.Tick,
                   "Checkpoint differs from the planned exact tick")
        end
        if name==canonical then expiry(s,h,proof,phase,selector.BeforeTick,lastClean) end
        for _,to in ipairs(sample.To) do
            assert(roles[to],"Unrecognized frozen recipient")
            if to=="B:2" then lastClean=phase.tick end
        end
        ticks[name],last=phase.tick,phase.tick
    end
    assert(ticks[canonical],"Missing canonical Full crash-away expiry checkpoint")
    h.samples,h.ticks,h.last=samples,ticks,last
end

local scopes={
    ["addon-disabled"]="nativeHostOperation",["movement-denied"]="nativeHostOperation",
    ["position-hidden"]="nativeHostOperation",["contact-hidden"]="nativeHostOperation",["grants-restored"]="nativeHostOperation",
    ["expired-generation"]="armedHostValidatorFixture",["bad-second-command"]="armedHostValidatorFixture",
    ["bad-worker-reply"]="armedHostValidatorFixture",["worker-interrupted"]="armedOwnedWorkerLoss",
    ["fresh-worker-control"]="recoveryReady"
}

local function pointer(c,i)
    assert(type(c.receiptPath)=="string","Missing native control receipt path")
    local dir,ordinal=c.receiptPath:match("^([a-z0-9%-]+)/control%-([1-9]%d*)%.json$")
    local suffix=dir and dir:match("^connection%-evidence%-([a-f0-9]+)$")
    assert((dir=="connection-evidence" or (suffix and #suffix==32)) and ordinal==decimal(i),
           "Bound native control receipt path differs from its producer contract")
    assert(type(c.receiptSha256)=="string" and #c.receiptSha256==64 and c.receiptSha256:match("^[0-9A-F]+$")
        and c.evidenceId==c.receiptPath.."@"..c.receiptSha256,
        "Bound native control receipt pointer differs from its pinned path and hash")
end

local function validator_outcomes(s,h,controls)
    local host=s.records.Host
    local stem=host.log:gsub("%.[^.]*$","")
    assert(host.stderr==stem..".stderr.log","Missing owned host validator stderr capture")
    local groups,identities={},{}
    lines(log_text(s,host.stderr),function(line,lineNo)
        if s.launcher.command=="live-session" then
            assert(not line:find("worker_lifetime_unavailable",1,true),"Incomplete native worker lifetime evidence")
        end
        if not line:match("^host_validator_fixture ") then return end
        local name,tick,target,seq=line:match("^host_validator_fixture control=(expired%-generation) tick=([1-9]%d*) target=([1-9]%d*) sequence=([1-9]%d*) refusal=Some%(Stale%)$")
        local request
        if not name then
            name,tick,request=line:match("^host_validator_fixture control=([a-z%-]+) tick=([1-9]%d*) request=([1-9]%d*) refusal=Reply unchanged=true$")
            assert(name=="bad-second-command" or name=="bad-worker-reply","Malformed or unconfirmed host validator fixture rejection")
        end
        local c=controls[name]
        local id=request and ("worker/"..request) or (name.."/"..seq)
        tick,target=tonumber(tick),tonumber(target)
        integer(tick,"validator tick")
        local request_id = request and s.data.decode(request,"Host refusal request ID")
        if request then
            integer(request_id,"validator request ID")
        else
            integer(target,"validator target tick")
            integer(tonumber(seq),"validator input sequence")
        end
        assert(c and not identities[id] and tick>=c.tick and tick<=h.ticks[name]
            and (not target or (target>=c.notBeforeTick and target<=h.ticks[name])),
            "Duplicate or out-of-window host validator fixture outcome")
        identities[id]=true
        local event={line=lineNo,control=name,tick=tick,targetTick=target,inputSequence=tonumber(seq),
                     requestId=request_id,refusal=request and "Reply" or "Stale"}
        if request then
            local e=h.worker[key(c.workerIncarnation,request)]
            assert(e and e.tick==tick and e.outcome=="reply" and e.returnedRequestId==event.requestId
                and e.returnedIncarnation==e.incarnation,"Host validator copy lacks its ordinary worker exchange counterpart")
            event.workerExchangeSequence=e.sequence
        end
        groups[name]=groups[name] or s.data.array()
        table.insert(groups[name],event)
    end)
    return groups
end

local function same(a,b)
    return not missing(a) and not missing(b) and #a.positionMm==3 and #b.positionMm==3
        and decimal(a.bodyId)==decimal(b.bodyId)
        and a.positionMm[1]==b.positionMm[1] and a.positionMm[2]==b.positionMm[2] and a.positionMm[3]==b.positionMm[3]
        and ((missing(a.owner) and missing(b.owner)) or (not missing(a.owner) and not missing(b.owner)
            and decimal(a.owner)==decimal(b.owner))) and a.contacts==b.contacts and a.revision==b.revision
end

local function unchanged(s,h,prior,sample,events)
    local name=sample.Id
    local finish=h.ticks[name]
    assert(prior and events and #events>0,"Missing actual host validator fixture outcome for "..name)
    local baseline=h.lane[prior].snapshot
    for _,v in ipairs(events) do
        assert(v.tick>prior and (not v.targetTick or v.targetTick>prior),
            "Host validator fixture precedes its observed baseline for "..name)
    end
    for t=prior+1,finish do
        local c=h.lane[t]
        assert(c and same(baseline,c.snapshot) and not missing(c.beforeXMm) and c.beforeXMm==c.afterXMm,
            "Authority changed during host validator fixture "..name)
    end
    local function no_cues(cues,label)
        for _,cue in ipairs(cues) do
            assert(cue.tick<=prior or cue.tick>finish,label.." emitted a cue during host validator fixture "..name)
        end
    end
    no_cues(h.cues,"Authority")
    assert(#sample.To>0,"Host validator fixture lacks frozen recipients for "..name)
    for _,recipient in ipairs(sample.To) do
        local role=roles[recipient]
        local binding,client=h.binding[role],s.clients[role]
        for _,t in ipairs({prior,finish}) do
            assert(same(baseline,client.snapshots[t]) and same(baseline,h.published[publication(binding.peer,binding.epoch,t)]),
                "Recipient disagrees with unchanged host validator state for "..name)
        end
        no_cues(client.cues,"Recipient")
    end
end

local function controls(s,h,out)
    local host=s.records.Host
    local planned,entries={},{}
    local needStderr,scoped=false,false
    for _,c in ipairs(s.launcher.controls or {}) do
        insert_unique(entries,c.name,c,"Duplicate planned native control receipt")
        if not missing(c.scope) then scoped=true end
    end
    for _,step in ipairs(s.plan.Steps) do
        if step.Action=="Control" then table.insert(planned,step) end
    end
    if #planned==0 and not scoped then return entries end
    local checked={}
    for i,step in ipairs(planned) do
        local name=step.Control
        local c=entries[name]
        assert(c and scopes[name] and not checked[name],"Missing, duplicate or unrelated planned native control receipt")
        pointer(c,i)
        positive(c,"notBeforeTick tick beforeTick")
        assert(c.scope==scopes[name] and c.nativeEvidenceId=="host-control-"..decimal(host.pid).."-"..i.."-"..decimal(c.tick)
            and c.role=="Host" and c.attempt==host.attempt and c.process==host.identity and c.serverPid==host.pid
            and c.requestOrdinal==i and c.beforeTick==step.BeforeTick and h.ticks[name] and c.tick>=c.notBeforeTick
            and c.tick<c.beforeTick and c.beforeTick<=h.ticks[name],"Bound native control receipt differs for "..name)
        if c.scope=="armedHostValidatorFixture" then needStderr=true end
        checked[name]=c
    end
    assert(#s.launcher.controls==#planned,"Unrelated native control receipt")
    local groups=needStderr and validator_outcomes(s,h,checked) or {}
    local prior
    for _,sample in ipairs(h.samples) do
        local c=checked[sample.Id]
        if c and c.scope=="armedHostValidatorFixture" then unchanged(s,h,prior,sample,groups[sample.Id]) end
        prior=h.ticks[sample.Id]
    end
    out.nativeControls=s.data.array()
    for _,step in ipairs(planned) do
        local c=checked[step.Control]
        table.insert(out.nativeControls,{control=c.name,scope=c.scope,receiptSha256=c.receiptSha256,hostProcess=host.identity,
            receiptOrdinal=c.requestOrdinal,armedTick=c.tick,observations=groups[c.name] or s.data.array()})
    end
    return checked
end

local function interrupted(s,h,out,entries,byId,receiptFile)
    local observed,host=s.launcher.workerInterruption,s.records.Host
    if missing(observed) and not receiptFile and not h.ticks["worker-interrupted"] then
        assert(#h.qualifications==0,"Unrelated worker qualification observation")
        return
    end
    assert(not missing(observed) and h.ticks["worker-interrupted"] and h.ticks["fresh-worker-control"]
        and observed.hostProcess==host.identity and observed.authorityLog==host.trace..".authority.jsonl",
        "Missing matching launcher worker interruption receipt")
    if not out.nativeControls then opaque(observed.evidenceId,"interruption evidence") end
    positive(observed,"controlTick process pid requestId requestTick incarnation qualificationSequence exchangeSequence "..
        "lostSequence replacementSequence replacementIncarnation replacementProcess replacementShutdownSequence recoveredExchangeSequence")
    assert(#h.qualifications==1,"Missing or unrelated worker qualification observation")
    local q=h.qualifications[1]
    positive(q,"tick requestId workerPid requestedIncarnation incarnation")
    assert(q.sequence==observed.qualificationSequence and q.outcome=="exited" and missing(q.refusal)
        and missing(q.failure) and missing(q.osErrorKind) and q.workerPid==observed.pid and q.incarnation==observed.incarnation
        and q.requestedIncarnation==q.incarnation and q.tick==observed.requestTick and q.requestId==observed.requestId
        and q.tick>=observed.controlTick,"Worker qualification does not confirm the selected owned exchange exit")
    local arm,restore=entries["worker-interrupted"],entries["fresh-worker-control"]
    assert(arm and arm.evidenceId==observed.evidenceId and arm.tick==observed.controlTick and
        (not out.nativeControls or (arm.workerIncarnation==q.incarnation and restore
            and restore.workerIncarnation==observed.replacementIncarnation)),
        "Worker qualification differs from the bound native control receipts")
    local old,new=byId[observed.process],byId[observed.replacementProcess]
    assert(old and old.pid==q.workerPid and old.hostPid==host.pid and old.stop=="deliberate-interruption"
        and type(old.exit)=="number" and old.exit%1==0 and old.exit~=0 and (missing(q.exitCode) or q.exitCode==old.exit),
        "Interrupted worker lacks matching actual child exit")
    local loss,start=h.workerLost[q.incarnation],h.workerReady[q.incarnation]
    local ready,stop=h.workerReady[observed.replacementIncarnation],h.workerShutdown[observed.replacementIncarnation]
    assert(start and start.workerPid==q.workerPid and start.sequence<q.sequence and loss and start.sequence<loss.sequence
        and loss.sequence==observed.lostSequence and loss.workerPid==q.workerPid and loss.failure and loss.failure.kind=="exited"
        and (missing(loss.failure.exitCode) or loss.failure.exitCode==old.exit)
        and observed.replacementIncarnation>q.incarnation and new and new.pid~=q.workerPid and new.hostPid==host.pid
        and ready and ready.sequence>loss.sequence and ready.sequence==observed.replacementSequence and ready.workerPid==new.pid
        and stop and stop.sequence==observed.replacementShutdownSequence and stop.workerPid==new.pid
        and stop.sequence>observed.recoveredExchangeSequence and ready.sequence<observed.recoveredExchangeSequence,
        "Worker interruption loss or replacement lifecycle differs from sidecar")
    local k=key(q.incarnation,q.requestId)
    local event=h.worker[k]
    local nonReply=event and (event.outcome=="expired" or event.outcome=="unavailable"
        or (event.outcome=="fault" and event.failure and event.failure.kind=="exited"
            and (missing(event.failure.exitCode) or event.failure.exitCode==old.exit)))
    local lane=h.lane[q.tick]
    assert(nonReply and event.workerPid==q.workerPid and event.sequence==observed.exchangeSequence
        and event.sequence>start.sequence and event.requestTick==q.tick and event.tick==q.tick
        and missing(event.returnedRequestId) and missing(event.returnedIncarnation)
        and event.tick<=h.ticks["worker-interrupted"] and lane and not missing(lane.beforeXMm) and lane.beforeXMm==lane.afterXMm,
        "Unproven worker interruption or committed effect at interrupted tick")
    if s.launcher.command=="live-session" then
        assert(lane.sequence==observed.interruptedCommitSequence and lane.sequence>event.sequence
            and missing(lane.requestId) and missing(lane.committedDirection),
            "Interrupted worker commit differs from its original receipt")
    end
    if receiptFile then
        local proof={schemaVersion=1,kind="worker-interrupted",runId=s.launcher.runId,sessionId=s.launcher.sessionId,
            authorityProcess=host.identity,workerPid=q.workerPid,incarnation=q.incarnation,requestId=q.requestId,
            tick=observed.controlTick,exitCode=old.exit,evidenceId=observed.evidenceId}
        for field,value in pairs(proof) do
            assert(receiptFile[field]==value,"Independent interruption receipt differs from observed sources")
        end
    end
    out.interruptedWorker={status="incomplete-prefix-only",terminalRecordPresent=false,incarnation=q.incarnation,
        qualificationSequence=q.sequence,exchangeSequence=event.sequence,committedPrefix=s.data.array(),
        observedWithoutLaneMotion=s.data.array()}
    return {observed=observed,old=old,loss=loss,q=q,event=event,key=k,restore=restore}
end

local function worker_values(row,process)
    if row.direction==nil and row.steps==nil and row.hits==nil and row.contactAck==nil then return end
    assert(row.outcome=="reply" and row.direction~=nil and row.steps~=nil and row.hits~=nil and row.contactAck~=nil,
        "Incomplete worker reply values or values on a nonreply")
    integer(row.direction,"returned worker direction",-2147483648,2147483647)
    for _,name in ipairs({"steps","hits","contactAck"}) do integer(row[name],"returned worker "..name,0,4294967295) end
    return {process=process,sourceSequence=row.sequence,pid=row.pid,incarnation=row.incarnation,requestId=row.requestId,
        requestTick=row.requestTick,direction=row.direction,steps=row.steps,hits=row.hits,contactAck=row.contactAck}
end

-- The plan interrupts the worker that served the display cue. Its completion
-- still counts when that loss is the qualified one, its exit code is the
-- qualification's, and the whole cue was journalled before the loss.
function cue_before_loss(h,lost,exchange,validated)
    local contact,limit=validated.contact,math.min(lost.loss.sequence,lost.q.sequence)
    if missing(contact) or missing(lost.q.exitCode) or lost.q.exitCode~=lost.old.exit
        or exchange.sequence>=limit or validated.sourceSequence>=limit then
        return false
    end
    local cue=decimal(contact.cueId)
    for _,rows in ipairs({h.cues,h.cuePublications}) do
        local seen=false
        for _,r in ipairs(rows) do
            if decimal(r.id)==cue then
                if r.sequence>=limit then return false end
                seen=true
            end
        end
        if not seen then return false end
    end
    return true
end

local faults={module=true,trap=true,fuel=true,deadline=true,refused=true,internal=true}
function completion(s,h,out,lost,record,ready,stop,row,seq,isLost)
    local inc=ready.incarnation
    assert(row.kind=="worker_completion" and row.schemaVersion==1 and row.pid==record.pid
        and row.incarnation==inc and row.sequence==seq,"Worker completion producer identity mismatch")
    opaque(row.requestId,"worker request")
    opaque(row.outcome,"worker outcome")
    integer(row.requestTick,"worker request tick")
    local k=key(inc,row.requestId)
    local e=h.worker[k]
    assert(e and e.requestTick==row.requestTick and e.workerPid==record.pid and e.sequence>ready.sequence
        and (isLost or e.sequence<stop.sequence) and not h.joined[k],"Worker PID, request or tick correlation mismatch")
    h.joined[k]=e.tick
    local process=decimal(record.identity)
    local reply=row.outcome=="reply" and e.outcome=="reply" and not missing(e.returnedRequestId)
        and decimal(e.returnedRequestId)==row.requestId and e.returnedIncarnation==inc
    local values=worker_values(row,process)
    if values then
        local validated=h.validated[k]
        assert(not validated or (values.direction==validated.direction and values.contactAck==(validated.contactAck and 1 or 0)),
            "Independent worker reply disagrees with the validated worker reply")
        out.workerReplyValues=out.workerReplyValues or s.data.array()
        table.insert(out.workerReplyValues,values)
        if validated and reply and not missing(s.plan.FullDisplay)
            and (not isLost or cue_before_loss(h,lost,e,validated)) then
            table.insert(h.display,{hostProcess=s.records.Host.identity,workerProcess=record.identity,disposition="validated",
                exchange=e,completion=row,workerReplyValues=values,validatedWorkerReply=validated,
                -- Never read this row as one from a cleanly closed worker.
                interruptedWorker=isLost or nil})
        end
    end
    local lane=h.lane[e.tick]
    local measured=lane and not missing(lane.beforeXMm) and not missing(lane.afterXMm)
    local commit=reply and measured and not missing(lane.requestId) and decimal(lane.requestId)==row.requestId
        and lane.beforeXMm~=lane.afterXMm
    if isLost then
        assert(e.tick<lost.q.tick and e.sequence<lost.loss.sequence,"Unproven pre-interruption committed prefix")
        local link={requestId=row.requestId,requestTick=row.requestTick,hostTick=e.tick}
        if commit then
            table.insert(out.interruptedWorker.committedPrefix,link)
        else
            assert((reply or (faults[row.outcome] and e.outcome=="fault")) and measured and lane.beforeXMm==lane.afterXMm,
                "Unproven pre-interruption committed prefix")
            table.insert(out.interruptedWorker.observedWithoutLaneMotion,link)
        end
        return
    end
    if lost and inc==lost.observed.replacementIncarnation and record.identity==lost.observed.replacementProcess
        and e.sequence==lost.observed.recoveredExchangeSequence and ready.sequence>lost.loss.sequence
        and e.tick>h.ticks["worker-interrupted"] and e.tick<=h.ticks["fresh-worker-control"] and commit then
        if s.launcher.command=="live-session" then
            assert(e.requestId==lost.observed.recoveredRequestId and e.requestTick==lost.observed.recoveredRequestTick
                and lane.sequence==lost.observed.recoveredCommitSequence and e.tick>=lost.restore.tick
                and e.sequence<lane.sequence and lane.sequence<stop.sequence
                and type(lane.beforeXMm)=="number" and type(lane.afterXMm)=="number"
                and (lane.committedDirection==1 or lane.committedDirection==-1)
                and (lane.afterXMm-lane.beforeXMm)*lane.committedDirection>0,
                "Worker recovery differs from its original receipt")
        end
        out.interruptedWorker.restart={incarnation=inc,process=process,requestId=row.requestId,hostTick=e.tick}
    end
    for _,sample in ipairs(h.samples) do
        local t=h.ticks[sample.Id]
        if t>=e.tick then
            table.insert(out.worker,{sample=sample.Id,tick=t,requestId=row.requestId,requestTick=row.requestTick,
                incarnation=inc,process=process,outcome=row.outcome,hostTick=e.tick})
            return
        end
    end
end

function observation_rows(s,name)
    local rows={}
    lines(log_text(s,name),function(line,i)
        local r=(s.decode or s.data.decode)(line,name.." line "..i)
        assert(s.data.is_object(r),"Expected an observation object")
        rows[i]=r
    end)
    return rows
end

local function worker_file(s,h,out,byPid,lost,name)
    local rows=observation_rows(s,name)
    local last=rows[#rows]
    assert(last,"Missing worker observations")
    positive(last,"incarnation pid")
    local hasFooter,inc=last.kind=="worker_footer",last.incarnation
    local ready,stop=h.workerReady[inc],h.workerShutdown[inc]
    local record=byPid[last.pid]
    assert(record and not h.seen[inc] and (name=="worker.log" or name=="worker.log.incarnation-"..decimal(inc))
        and last.schemaVersion==1 and ready and ready.workerPid==last.pid,
        "Missing complete worker footer or worker identity mismatch")
    if s.launcher.command=="live-session" then
        local expected=inc==1 and "worker.log" or "worker.log.incarnation-"..decimal(inc)
        assert(record.incarnation==inc and name==expected and s.files[path.join(s.logs,name)]==s.logSha256[name],
            "Worker completion stream differs from its native lifetime")
    end
    h.seen[inc],byPid[last.pid]=true,nil
    local isLost=lost and inc==lost.q.incarnation
    if isLost then
        assert(not hasFooter and record==lost.old and ready.sequence<lost.loss.sequence and not stop,
            "Interrupted worker lacks matching actual child exit or has conflicting terminal evidence")
    else
        assert(hasFooter and last.complete==true and record.exit==0 and stop and stop.workerPid==record.pid
            and stop.clean==true and stop.sequence>ready.sequence and not h.workerLost[inc],
            "Missing complete worker footer or clean worker shutdown")
        rows[#rows]=nil
        assert(last.attemptedRecords==#rows and last.writtenRecords==#rows and last.droppedRecords==0,
            "Incomplete producer accounting")
    end
    local before=#out.worker
    for i,r in ipairs(rows) do completion(s,h,out,lost,record,ready,stop,r,i,isLost) end
    assert(isLost or #out.worker>before,"Worker incarnation has no matched checkpoint observations")
end

local function join_logs(s,h,out,byPid,lost)
    local names,base={},false
    for _,file in ipairs(os.files(path.join(s.logs,"worker.log*"),{hidden=true})) do
        local name=path.filename(file)
        if name=="worker.log" or name:match("^worker%.log%.incarnation%-[1-9]%d*$") then
            if name=="worker.log" then base=true end
            table.insert(names,name)
        end
    end
    assert(base and #names==#s.launcher.workers,"Missing or extra independently observed worker logs")
    table.sort(names)
    h.seen,h.joined,h.display={},{},s.data.array()
    for _,name in ipairs(names) do worker_file(s,h,out,byPid,lost,name) end
    assert(empty(byPid) and #out.worker>0,"Missing declared worker trace")
    if lost then
        assert(#out.interruptedWorker.committedPrefix>0 and out.interruptedWorker.restart,
            "Missing verified interrupted prefix or fresh post-restart commit")
    end
    for k,e in pairs(h.worker) do
        if e.tick<=h.last and (e.outcome=="reply" or e.outcome=="fault") and not h.joined[k] then
            assert(lost and e.sequence==lost.event.sequence and k==lost.key and e.outcome=="fault"
                and e.failure and e.failure.kind=="exited","Missing independently observed worker completion")
        end
    end
end

-- Only the first return value belongs in the normalized capture. The second is
-- the raw joined worker lineage consumed by the independent Full display review.
function join(ctx,flags,state)
    local s=state
    null=s.data.decode("null")
    assert(path.is_absolute(s.logs) and os.isdir(s.logs) and not os.islink(s.logs),"Expected an ordinary capture directory")
    local byPid,byId=processes(s)
    local h=index(s)
    checkpoints(ctx,s,h,receipt(ctx,s,flags["peer-expiry-receipt"]))
    local out={worker=s.data.array()}
    if #h.replies>0 then out.validatedWorkerReplies=h.replies end
    local entries=controls(s,h,out)
    local lost=interrupted(s,h,out,entries,byId,receipt(ctx,s,flags["interruption-receipt"]))
    join_logs(s,h,out,byPid,lost)
    return out,h.display
end
