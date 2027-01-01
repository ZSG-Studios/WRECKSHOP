local script_dir=os.scriptdir()
local identity=import("identity",{rootdir=script_dir,anonymous=true})
-- Map the frozen Full checkpoints to the original journal and per-attempt
-- captures. Preserve disagreements and replayed cues for independent comparison.
local order={"A","B","BClean","BCrash"}
local destinations={["A:1"]="A",["B:1"]="B",["B:2"]="BClean",["B:3"]="BCrash"}

local function opaque(value)
    return type(value)=="string" and #value<=128 and value:match("^[a-zA-Z0-9][a-zA-Z0-9_.%-]*$")~=nil
end

local function integer(value)
    return type(value)=="number" and value%1==0
        and (math.abs(value)<=9007199254740991 or (math.type and math.type(value)=="integer"))
end

local function id(value)
    if identity.wide(value) then return identity.decimal(value) end
    assert(integer(value) and value>0,"Expected positive exact capture identity")
    if math.type and math.type(value)=="integer" then return tostring(value) end
    return string.format("%.0f",value)
end

local function read_row(s,line,label)
    assert(type(line)=="string" and #line<=65536,"Missing or oversized "..label)
    local r=(s.decode or s.data.decode)(line,label)
    assert(s.data.is_object(r),"Expected one object for "..label)
    return r
end

local function display_recipient(s,role,header)
    local capture,rec=s.captures[role],s.records[role]
    local n=#capture-2
    assert(n>=1,"Missing original closed client timing capture")
    for i=1,n do
        local row=read_row(s,capture[i+1],role.." timing sample")
        assert(row.kind=="frame" or row.kind=="link","Unexpected original client timing observation")
        assert(row.sequence==i,"Missing or repeated producer sequence")
    end
    local footer=read_row(s,capture[n+2],role.." timing footer")
    assert(footer.kind=="end" and footer.attempted==n and footer.written==n and footer.droppedRecords==0,
           "Incomplete original client timing capture")
    return {Header=header,Log=rec.log,RunId=s.launcher.sessionId,SessionId=s.launcher.sessionId,
        Process=rec.identity,Complete=true,Dropped=footer.droppedRecords,Observations=s.clients[role]}
end

local function bind_clients(s,src,trace,projection)
    local session=s.launcher.sessionId
    local host=s.records.Host
    src.header(read_row(s,s.hostTiming[1],"Host timing header"),session,host.identity,"authority")
    local seen,players,epochs={},{},{}
    local function process(role,record)
        local identity=id(record.identity)
        assert(not seen[identity] and (trace.processes[role]==nil or trace.processes[role]==identity),
            "Duplicate or inconsistent manifest process identity")
        trace.processes[role],seen[identity]=identity,true
        return identity
    end
    process("authority",host)
    for _,role in ipairs(order) do
        local c,r=s.clients[role],s.records[role]
        local header=read_row(s,s.captures[role][1],role.." timing header")
        src.header(header,session,r.identity,"client")
        local processId=process(role,r)
        local baseline=c.baseline
        local binding=s.journal.admissions[baseline.epoch]
        assert(binding and binding.epoch==baseline.epoch and (r.peer==nil or r.peer==projection.null or binding.peer==r.peer)
            and not epochs[binding.epoch] and (not c.binding or (c.binding.peer==binding.peer
                and c.binding.epoch==binding.epoch and c.binding.player==binding.player)),
            "Missing, ambiguous or reused observed client admission")
        local actor=role=="A" and "A" or "B"
        local player=id(binding.player)
        assert((not players[actor] or players[actor]==player)
            and (not projection.actors[player] or projection.actors[player]==actor),"Inconsistent stable actor binding")
        epochs[binding.epoch],players[actor],projection.actors[player]=true,player,actor
        c.binding=binding
        projection.rows[role],projection.cursor[role]={},1
        local v=c.view
        local shown=v and c.snapshots[v.tick]
        assert(shown and v.epoch==binding.epoch and v.bodyId==shown.bodyId,"Missing client movement view or matching confirmed snapshot")
        table.insert(trace.clientViews,{role=role,process=processId,tick=v.tick,bodyId=id(v.bodyId)})
        if role=="BClean" and r.stopDiagnostics and r.stopDiagnostics.verdict=="crash-exit" then
            trace.crashedClientTiming={role=role,process=processId,status="identity-header-only",timingFooterVerified=false}
        end
        if projection.fullDisplay and (role=="A" or role=="B") then
            projection.display[role]=display_recipient(s,role,header)
        end
    end
    for role in pairs(trace.processes) do
        assert(role=="authority" or s.clients[role],"Unexpected manifest process role")
    end
end

local function phases(s)
    local seen={}
    s.phases=s.phases or {}
    assert(s.data.is_array(s.launcher.phases),"Missing launcher checkpoint inventory")
    for _,p in ipairs(s.launcher.phases) do
        assert(opaque(p.signal) and not seen[p.signal],"Duplicate or invalid launcher checkpoint")
        seen[p.signal]=p
    end
    for name,p in pairs(s.phases) do
        assert(seen[name]==p,"Unbound launcher checkpoint")
    end
    for name,p in pairs(seen) do s.phases[name]=p end
end

local function client_line(s,role,snap)
    local line=s.traceLines[role][snap.line]
    assert(line,"Missing client observation source line")
    local epoch,tick,body=line:match("^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+) ")
    assert(tonumber(epoch)==snap.epoch and tonumber(tick)==snap.tick and body==id(snap.bodyId),
           "Client observation differs from its source line")
end

local function host_source(s,p,record,commit,null)
    if record.authority==record.trace..".authority.jsonl" and p.log==record.authority then
        -- The authority header is line one. Journal rows exclude header and footer.
        local journal=s.journal.rows
        assert(p.line>=2 and p.line<=#journal+1,"Missing authority journal checkpoint line")
        local row=journal[p.line-1]
        assert(row.kind=="laneCommit" and row.tick==p.tick and row.sequence==commit.sequence,
            "Checkpoint does not match the exact authority journal source line")
    elseif (record.authority==nil or record.authority==null or record.authority=="") and p.log==record.trace then
        assert(p.line>=2 and p.line<=#s.hostTiming,"Missing authority checkpoint source line")
        local row=read_row(s,s.hostTiming[p.line],"Host timing checkpoint")
        assert(row.kind=="tick" and row.tick==p.tick,"Checkpoint does not match the authority source line")
    else raise("Checkpoint cites the wrong producer log") end
end

local function checkpoint(s,src,name,last,null)
    local signal,p=s.plan.Signals[name],s.phases[name]
    local rec=p and s.records[p.role]
    assert(signal and rec and p.role==signal.SourceRole and p.process==rec.identity and p.attempt==rec.attempt,
        "Missing or mismatched observed scenario checkpoint "..name)
    assert(src.positive(p.tick) and src.positive(p.line),"Invalid checkpoint tick or source line")
    local commit=s.journal.commits[p.tick]
    assert(p.tick>last and commit and commit.tick==p.tick and commit.snapshotStatus=="observed" and commit.snapshot,
        "Missing exact committed checkpoint "..name)
    local c=s.clients[p.role]
    if signal.Kind=="FirstBaseline" then
        assert(c and signal.Attempt==p.attempt and p.tick<=signal.ByTick and c.baseline.tick==p.tick
            and c.baseline.line==p.line,"Checkpoint does not select the observed first baseline")
    else
        assert((signal.Kind=="ConfirmedTick" or signal.Kind=="ConfirmedTickAfterPeerExpiry") and signal.Tick==p.tick,
            "Checkpoint differs from the planned exact tick")
    end
    if p.role=="Host" then
        host_source(s,p,rec,commit,null)
    else
        local snap=c.snapshots[p.tick]
        assert(p.log==rec.log and snap and p.line==snap.line and p.epoch==snap.epoch,
            "Checkpoint does not match the client source line")
        client_line(s,p.role,snap)
    end
    return commit
end

local function snapshot(s,projection,trace,sample,tick,process,state,cues)
    local body=id(state.bodyId)
    assert(body==trace.bodyId and s.data.is_array(state.positionMm) and #state.positionMm==3
        and integer(state.revision) and state.revision>=0 and integer(state.contacts) and state.contacts>=0,
        "Invalid observation snapshot for "..sample)
    for _,axis in ipairs(state.positionMm) do assert(integer(axis),"Invalid positionMm coordinate") end
    local owner="none"
    if state.owner~=nil and state.owner~=projection.null and state.owner~="" then
        owner=projection.actors[id(state.owner)]
        assert(owner,"Owner has no observed actor binding")
    end
    return {runId=trace.runId,sessionId=trace.sessionId,process=process,sample=sample,tick=tick,bodyId=body,
        positionMm=s.data.array({state.positionMm[1],state.positionMm[2],state.positionMm[3]}),owner=owner,
        contacts=state.contacts,revision=state.revision,cueIds=cues}
end

local function recipients(s,projection,trace,sample,tick)
    local seen={}
    assert(s.data.is_array(sample.To),"Missing frozen recipient set")
    for _,target in ipairs(sample.To) do
        local role=destinations[target]
        assert(role and not seen[target],"Invalid or duplicate frozen recipient sample")
        seen[target]=true
        local c=s.clients[role]
        local peer,epoch=c.binding.peer,c.binding.epoch
        local observed=c.snapshots[tick]
        local pub=s.journal.published[identity.publication(peer,epoch,tick)]
        assert(observed and observed.tick==tick and observed.epoch==epoch and pub and pub.peer==peer and pub.epoch==epoch
            and pub.tick==tick and s.data.is_object(pub.state),"Missing exact client checkpoint or host publication")
        client_line(s,role,observed)
        local deliveries=s.data.array()
        local cursor=projection.cursor[role]
        while c.cues[cursor] and c.cues[cursor].deliveredThrough<=tick do
            local cue=c.cues[cursor]
            local line=s.traceLines[role][cue.line]
            assert(line,"Missing original client cue source line")
            local cueEpoch,cueTick,raw=line:match("^client_cue local_us=%d+ epoch=(%d+) tick=(%d+) id=(%d+)$")
            assert(opaque(raw) and tonumber(cueEpoch)==epoch and tonumber(cueTick)==cue.tick and raw==id(cue.id)
                and cue.tick<=cue.deliveredThrough,"Malformed or uncorrelated client cue")
            table.insert(deliveries,raw)
            cursor=cursor+1
        end
        projection.cursor[role]=cursor
        -- A publication proves the producer sent a state. Keep the actual client
        -- observation so that a mismatch is visible to the comparison.
        local row=snapshot(s,projection,trace,sample.Id,tick,trace.processes[role],observed,deliveries)
        row.recipient,row.epoch=target:sub(1,1),tonumber(target:sub(3))
        table.insert(projection.rows[role],row)
    end
end

function verify_clean_retirement(s,src,away_tick)
    local original=s.records.B
    local admission=s.clients.B.binding
    local replacement=s.clients.BClean.binding
    local output={}
    for _,line in ipairs(s.traceLines.B) do
        if line:match("^client_leave ") or line:match("^host_stop ") then table.insert(output,line) end
    end
    local status=import("status",{rootdir=path.join(script_dir,"../../launch"),anonymous=true})
    local failure,stop=status.stop_failure("B","Clean",original.exit,output,{},admission.epoch)
    local retired=s.journal.retired[admission.epoch]
    assert(original.attempt==1 and original.stop=="Clean" and original.exit==0 and
        not failure and stop and stop.verdict=="client-local-disconnect" and
        s.data.is_object(original.stopDiagnostics) and original.stopDiagnostics.verdict==stop.verdict and
        original.stopDiagnostics.epoch==stop.epoch and original.stopDiagnostics.requestedTick==stop.requestedTick and
        retired and retired.epoch==admission.epoch and retired.peer==admission.peer and
        retired.player==admission.player and retired.reason=="clean" and
        src.positive(retired.tick) and stop.requestedTick<=retired.tick and retired.tick<=away_tick and
        admission.sequence<retired.sequence and retired.sequence<replacement.sequence and
        src.positive(replacement.tick) and away_tick<replacement.tick,
        "Original Full clean stop and Host retirement differ")
end

function project(ctx,state,src,trace,expected)
    local s=state
    assert(s.data.is_array(expected) and #expected==25 and s.data.is_object(trace.processes)
        and trace.schemaVersion==1 and trace.scope=="windows-live" and trace.droppedRecords==0
        and opaque(trace.runId) and trace.runId==s.launcher.runId and trace.sessionId==id(s.launcher.sessionId),
        "Missing original Full observation envelope or checkpoint set")
    local null=s.data.decode("null")
    local projection={actors={},rows={},cursor={},display={},null=null,
        fullDisplay=(s.plan.FullDisplay~=nil and s.plan.FullDisplay~=null) or s.plan.D29Exercise=="FullDisplay"}
    trace.authority,trace.recipients,trace.clientViews=s.data.array(),s.data.array(),s.data.array()
    bind_clients(s,src,trace,projection)
    phases(s)
    local seen,last={},0
    for _,sample in ipairs(expected) do
        assert(opaque(sample.Id) and not seen[sample.Id],"Authority samples do not match the frozen order")
        seen[sample.Id]=true
        local commit=checkpoint(s,src,sample.Id,last,null)
        local tick=commit.tick
        if s.launcher.command=="live-session" and sample.Id=="b-clean-away" then
            verify_clean_retirement(s,src,tick)
        end
        if not trace.bodyId then trace.bodyId=id(commit.snapshot.bodyId) end
        local cues=s.data.array()
        for _,cue in ipairs(s.journal.cues) do
            if cue.tick>last and cue.tick<=tick then table.insert(cues,id(cue.id)) end
        end
        table.insert(trace.authority,snapshot(s,projection,trace,sample.Id,tick,trace.processes.authority,commit.snapshot,cues))
        recipients(s,projection,trace,sample,tick)
        last=tick
    end
    -- The original normalization joins in client role order, then sample order.
    for _,role in ipairs(order) do
        local nextCue=s.clients[role].cues[projection.cursor[role]]
        assert(not nextCue or nextCue.deliveredThrough>last,"Unassigned client cue")
        for _,row in ipairs(projection.rows[role]) do table.insert(trace.recipients,row) end
    end
    assert(#trace.authority==25 and #trace.recipients==44 and #trace.clientViews==4,"Incomplete Full checkpoint coverage")
    return projection.display
end
