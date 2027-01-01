-- Project a public host journal and the two independent recipient streams.
-- Every sequence in these tables is an original ordinal, never the position in a filtered list.
local function parse_client(h,role,client,anchor,oracle,live)
    local id=h.identifier or tonumber
    local views, offers, outcomes, cues, confirmations = {},{},{},{},{}
    local prior, setup, settled
    for index,line in ipairs(client.Lines) do
        local kind = line:match("^(%S+)")
        if kind == "client_observation" then
            local v = h.view(line,h.identifier)
            assert(v and v.epoch==client.Epoch and (not prior or v.tick > prior.tick),
                "malformed or out-of-order client confirmation")
            v.sequence=index
            prior=v
            table.insert(confirmations,v)
            if v.tick >= anchor and v.tick <= anchor+57 then table.insert(views,v) end
        elseif kind == "client_input" then
            local e,n,after,target,action = line:match("^client_input local_us=%d+ epoch=(%d+) sequence=(%d+) confirmed_tick=(%d+) target_tick=(%d+) action=(%a+)$")
            e,n,after,target=id(e),tonumber(n),tonumber(after),tonumber(target)
            assert(role=="A" and action, "unexpected passive input or malformed offer")
            if action=="take" then
                if setup or e~=client.Epoch or n~=1 or not prior or after~=prior.tick or
                   after < anchor-788 or after>=anchor-782 or target~=anchor-782 then
                    return nil,"Unexpected setup Take in scored A source"
                end
                setup=n
            else
                local event=#offers
                assert(action=="right" and e==client.Epoch and prior and after==prior.tick and
                    n==event+2 and after<=anchor+event and after>=anchor+event-(live and 4 or 0) and target==anchor+12+event,
                    "authored input lost its original confirmation or target")
                table.insert(offers,{sequence=index,confirmation=prior.sequence,input=n,epoch=e,target=target,tick=after})
            end
        elseif kind == "client_outcome" then
            local e,n,through,tick,raw,refusal = line:match("^client_outcome local_us=%d+ epoch=(%d+) sequence=(%d+) settled_through=(%d+) tick=(%d+) request_id=(%d+) refusal=(.+)$")
            e,n,through,tick=id(e),tonumber(n),tonumber(through),tonumber(tick)
            assert(role=="A" and e==client.Epoch and raw, "malformed outcome or passive settlement")
            if n==setup then
                if through<n or tick~=anchor-782 or refusal~="None" then
                    return nil,"Setup Take lacks successful on-target settlement"
                end
                -- Ownership settles on the Host. Only movement carries a guest request.
                if raw~="0" then return nil,"Setup Take carries a guest request ID" end
                if settled then return nil,"Repeated ordinary setup Take outcome" end
                settled=true
            else
                if raw=="0" then return nil,"Movement outcome lacks a guest request ID" end
                local request=id(raw)
                assert(h.integer(request),"malformed movement request ID")
                local event=oracle.survive[#outcomes+1]
                local offer=event and offers[event+1]
                assert(offer and offer.epoch==e and offer.input==n and offer.target==tick and
                    n==event+2 and through>=n and tick==anchor+12+event and refusal=="None",
                    "unexpected or refused movement outcome")
                table.insert(outcomes,{sequence=index,tick=tick,input=n,epoch=e,request=request})
            end
        elseif kind == "client_cue" then
            local e,tick,cue = line:match("^client_cue local_us=%d+ epoch=(%d+) tick=(%d+) id=(%d+)$")
            assert(id(e)==client.Epoch and prior and prior.tick>=tonumber(tick) and
                   prior.tick<=anchor+57 and tonumber(tick)==anchor+oracle.cue, "recipient cue outside confirmation window")
            table.insert(cues,{sequence=index,tick=tonumber(tick),id=id(cue)})
        end
    end
    if role=="A" and not settled then return nil,"Missing setup Take or outcome" end
    assert(#views==58 and #cues==1 and #offers==(role=="A" and 5 or 0),"incomplete recipient projection")
    return {views=views,cues=cues,offers=offers,outcomes=outcomes,confirmations=confirmations}
end

function setup(h,client,anchor,oracle)
    local result,why = parse_client(h,"A",client,anchor,oracle)
    return why or "pass"
end

local groups = {rawArrival="RawArrivals",sourceSlot="SourceSlots",retryDisposition="RetryDispositions",
    decision="Decisions",scheduledRelease="Intake",queued="Queue",collected="Collected",queueDisposition="Dispositions",
    host_input_collected="HostInputCollected",appliedLaneInput="AppliedMotion",laneCommit="Authority",
    worker="HostExchanges",validatedWorkerReply="CueAcknowledgements",committedCue="HostCues",publishCue="Publications"}

local function journal(h,x,anchor,live)
    local j,id=x.AuthorityCapture,x.Identity
    local last,stop=j[#j],j[#j-1]
    assert(h.matches(j[1],{kind="authorityCapture",schemaVersion=1,runId=id.Run,sessionId=id.Session,process=id.Host})
        and h.matches(last,{kind="end",complete=true,stopComplete=true,droppedRecords=0,incompleteTicks=0,
            workerTelemetryDrops=0,written=#j-2,attempted=#j-2}) and last.lastTick>=anchor+57,
        "Host capture identity, count or closure is incomplete")
    assert(h.matches(stop,{kind="hostStop",tick=last.lastTick,debt=0,appExitCode=0,sessionClosed=true,
        endpointStopped=true,workerAtAppExit=true,workerShutdown=true}),"Host did not record actual clean closure")
    local streams={}
    for _,name in pairs(groups) do streams[name]={} end
    for i=2,#j-1 do
        local r=j[i]
        assert(r.sequence==i-1,"Authority source sequence gap, duplicate or reordering")
        local name = groups[r.kind]
        if live and name then
            assert(name~="RawArrivals" and name~="SourceSlots" and name~="RetryDispositions" and
                name~="Decisions" and name~="Intake" and name~="Queue" and name~="Collected" and name~="Dispositions",
                "unframed gameplay trial row")
            local tick=r.kind=="host_input_collected" and r.collectedTick or r.tick
            assert(h.integer(tick,0),"invalid Host projection coordinate")
            if tick<anchor or tick>anchor+57 or (r.kind=="validatedWorkerReply" and r.contactAck~=true) then name=nil end
        end
        if r.kind=="gameplayTrial" then
            name=groups[r.eventKind]
            assert(name and r.leg==x.Leg and r.action=="right" and r.player==x.ClientA.Player and
                   r.peer==x.ClientA.Peer and r.epoch==x.ClientA.Epoch and h.integer(r.event,0) and r.event<5 and
                   r.targetTick==anchor+12+r.event and r.inputSequence==r.event+2 and
                   h.integer(r.formationRef) and h.integer(r.occurrenceRef),"wrong trial event identity")
        end
        if name then table.insert(streams[name],r) end
    end
    return streams
end

local function project_queue(p,x,t,oracle,streams,callbacks,full)
    local h=p.common
    local j=x.AuthorityCapture
    local arrivals,occurrences,formations={},{},{}
    local priorOrdinal=0
    for index,r in ipairs(streams.RawArrivals) do
        assert(r.provenance=="observed" and h.integer(r.arrivalOrdinal) and r.arrivalOrdinal>priorOrdinal and
               (p.live or r.arrivalOrdinal==index) and not occurrences[r.occurrenceRef] and
               (r.arrivalKind=="original" or r.arrivalKind=="retry"), "invalid raw occurrence provenance")
        occurrences[r.occurrenceRef]=true
        priorOrdinal=r.arrivalOrdinal
        arrivals[priorOrdinal]=r
        if r.arrivalKind=="original" then
            assert(not formations[r.event] and h.integer(r.arrivalTick) and r.arrivalTick<=t+r.event and
                (p.live or r.arrivalTick==t+r.event),"duplicate or shifted original")
            for _,other in pairs(formations) do assert(other.formationRef~=r.formationRef,"reused original formation") end
            formations[r.event]=r
        elseif p.live then
            assert(formations[r.event] and formations[r.event].formationRef==r.formationRef,"retry precedes original")
        end
    end
    assert(h.count(formations)==5 and #streams.SourceSlots==5 and #streams.Decisions==5 and
        #streams.RawArrivals==5+#streams.RetryDispositions,"incomplete trial input inventory")
    local previous,last_application,retries=0,0,{}
    for _,r in ipairs(j) do
        local tick
        if r.kind=="gameplayTrial" then
            if r.eventKind~="rawArrival" then
                local retry=r.eventKind=="retryDisposition"
                local source=arrivals[retry and r.arrivalOrdinal or r.originalArrivalOrdinal]
                if not source or source.arrivalKind~=(retry and "retry" or "original") or source.sequence>=r.sequence
                    or r.formationRef~=source.formationRef or r.occurrenceRef~=source.occurrenceRef or r.event~=source.event then
                    return "Trial row lost its actual source formation or occurrence"
                end
                if retry then
                    local original=formations[r.event]
                    assert(original.arrivalOrdinal==r.originalArrivalOrdinal and original.formationRef==source.formationRef
                      and not retries[source] and r.disposition=="excluded-retry" and r.dispositionTick>=source.arrivalTick,
                      "retry lost its original formation or disposition")
                    retries[source]=true
                else
                    assert(r.sourceTick==t+r.event and r.availableTick==source.arrivalTick,"changed source slot or availability")
                end
            end
            local timeField={rawArrival="arrivalTick",sourceSlot="sourceTick",decision="decisionTick",
                scheduledRelease="actualReleaseTick",queued="queueTick",collected="collectedTick",
                queueDisposition="dispositionTick",retryDisposition="dispositionTick"}
            assert(timeField[r.eventKind],"unknown trial event boundary")
            tick=r[timeField[r.eventKind]]
            assert(h.integer(tick),"invalid trial event coordinate")
            if r.eventKind=="sourceSlot" or r.eventKind=="decision" or r.eventKind=="collected" then
                assert(r.applicationTick==tick and h.integer(r.applicationOrder)
                    and r.applicationOrder>last_application,"trial decision source or stamp differs")
                last_application=r.applicationOrder
            end
        elseif r.kind=="host_input_collected" and (not p.live or (r.collectedTick>=t and r.collectedTick<=t+57)) then
            tick=r.collectedTick
        end
        if tick and full then
            assert(tick>=previous and tick<=t+57,"authority event journal out of order")
            previous=tick
        end
    end
    local expected_plans={}
    for i,entry in ipairs(oracle.intake) do
        local event,copy,offset=entry[1],entry[2],entry[3]
        expected_plans[event]=expected_plans[event] or {}
        assert(not expected_plans[event][copy],"duplicate authored trial release")
        expected_plans[event][copy]={releaseOrdinal=i-1,plannedReleaseTick=t+offset}
    end
    local function matches_plan(actual,expected)
        if not expected then return actual==p.json.purenull end
        return p.data.is_object(actual) and h.equal(actual,expected)
    end
    local source_fields={"originalArrivalOrdinal","event","formationRef","occurrenceRef",
        "peer","player","epoch","inputSequence","action","targetTick","availableTick","sourceTick"}
    for i=1,5 do
        local slot,d=streams.SourceSlots[i],streams.Decisions[i]
        assert(slot.event==i-1 and d.event==i-1 and d.sequence>slot.sequence and d.decisionTick==t+i-1
            and slot.applicationOrder<d.applicationOrder,
            "trial decision source or stamp differs")
        for _,field in ipairs(source_fields) do
            assert(d[field]==slot[field],"trial decision source or stamp differs")
        end
        local planned=expected_plans[d.event] or {}
        assert(d.dropped==(planned[0]==nil) and matches_plan(d.plannedOriginal,planned[0])
            and matches_plan(d.plannedCopy,planned[1]),"trial decision plan differs from the selected profile")
    end
    for _,name in ipairs({"Intake","Queue","Collected","Dispositions","HostInputCollected"}) do
        if #streams[name]~=#oracle.intake then
            local label=name=="HostInputCollected" and "NativeCollect" or (name=="Collected" and "CollectEvidence" or name)
            return "Wrong genuine "..label.." count"
        end
    end
    local byOrdinal,last={},0
    for _,r in ipairs(streams.Dispositions) do
        local ord=r.releaseOrdinal
        if not h.integer(ord,0) or ord>=#oracle.intake or byOrdinal[ord] then return "Invalid or duplicate terminal release ordinal" end
        assert(r.dispositionTick>=last,"terminal disposition observation order differs")
        byOrdinal[ord],last=r,r.dispositionTick
    end
    local prevOrder, prevCollect, used=nil,0,{}
    for i,expected in ipairs(oracle.intake) do
        local event,copy,release=expected[1],expected[2],t+expected[3]
        local rel,q,c,d=streams.Intake[i],streams.Queue[i],streams.Collected[i],byOrdinal[i-1]
        local native=streams.HostInputCollected[i]
        if callbacks[i]~=native.sequence then return "Independent native Collect inventory differs" end
        for _,stage in ipairs({rel,q,c,d}) do
            assert(h.matches(stage,{event=event,copy=copy,releaseOrdinal=i-1,actualReleaseTick=release,plannedReleaseTick=release}),
                   "release or copy differs from the selected profile")
        end
        local decision=streams.Decisions[event+1]
        local planned=copy==0 and decision.plannedOriginal or decision.plannedCopy
        assert(not decision.dropped and decision.sequence < rel.sequence and
            h.matches(rel,{releaseOrdinal=planned.releaseOrdinal,plannedReleaseTick=planned.plannedReleaseTick}) and
            rel.actualReleaseTick>=decision.sourceTick and
               rel.sequence<q.sequence and q.sequence<native.sequence and native.sequence+1==c.sequence and c.sequence<d.sequence and
               q.queueTick==release and h.integer(q.lastCollectedTick) and q.lastCollectedTick<=release and
               (p.live or q.lastCollectedTick<release) and q.lastCollectedTick<q.targetTick and q.targetTick-q.lastCollectedTick<=16 and
               c.collectedTick>=release and c.collectedTick<=c.targetTick and
               d.dispositionTick>=c.collectedTick and d.dispositionTick<=t+57 and d.disposition==(copy==0 and "selected" or "coalesced"),
               "release, collection or disposition chronology differs")
        assert(c.provenance=="observed" and c.callbackRef==native.sequence and not used[c.callbackRef] and
            h.matches(native,{player=c.player,peer=c.peer,epoch=c.epoch,action="right",inputSequence=c.inputSequence,
                targetTick=c.targetTick,collectedTick=c.collectedTick}) and c.applicationTick==c.collectedTick and
            h.integer(native.collectOrdinal) and native.collectOrdinal>prevCollect and h.integer(c.applicationOrder),
            "invalid native callback binding")
        if prevOrder then
            assert(c.priorCallbackStatus=="observed" and c.priorCallbackApplicationOrder==prevOrder and
                   c.applicationOrder>prevOrder,"incorrect preceding application callback")
        else
            assert(c.priorCallbackStatus=="noneObserved" and (c.priorCallbackApplicationOrder==nil or
               c.priorCallbackApplicationOrder==p.json.null or c.priorCallbackApplicationOrder==p.json.purenull),
               "invented prior callback")
        end
        used[c.callbackRef],prevOrder,prevCollect=true,c.applicationOrder,native.collectOrdinal
    end
    assert(#callbacks==#oracle.intake,"native callback inventory count differs")
end

local function coverage(h,x,t,policy,streams,a,b,body)
    assert(#streams.Authority==58 and #streams.HostCues==1 and #streams.CueAcknowledgements==1 and
        #streams.Publications==2,"incomplete authority or cue stream")
    local cue,ack=streams.HostCues[1],streams.CueAcknowledgements[1]
    local tick=t+policy.cue
    assert(cue.tick==tick and h.integer(cue.id) and ack.contactAck==true and ack.tick==tick and
        ack.sequence<cue.sequence and h.matches(ack.contact,{bodyId=body,beginTick=tick-1,cueId=cue.id}),
        "worker cue attribution differs")
    for _,role in ipairs({"A","B"}) do
        local who=x["Client"..role]
        local pub=h.filter(streams.Publications,"peer",who.Peer)
        local seen=role=="A" and a.cues[1] or b.cues[1]
        assert(#pub==1 and h.matches(pub[1],{epoch=who.Epoch,tick=tick,id=cue.id}) and
            pub[1].sequence>cue.sequence and seen.id==cue.id and seen.tick==tick,"missing recipient publication or delivery")
    end
    for i,r in ipairs(streams.Authority) do
        local offset=i-1
        local xpos=offset<12 and -100 or policy.positions[math.min(offset-11,5)]
        local v=r.snapshot
        assert(r.tick==t+offset and r.snapshotStatus=="observed" and r.began==(offset==policy.cue-1) and
            h.matches(v,{bodyId=body,owner=x.ClientA.Player,contacts=offset>=policy.cue-1 and 1 or 0}) and
            h.equal(v.positionMm,{xpos,0,0}) and h.integer(v.revision),"host physics differs at offset "..offset)
        for _,obs in ipairs({a.views[i],b.views[i]}) do
            assert(obs.tick==r.tick and h.matches(obs,{owner=v.owner,bodyId=v.bodyId,revision=v.revision,contacts=v.contacts})
                and h.equal(obs.positionMm,v.positionMm),"recipient diverged from authority at offset "..offset)
        end
    end
end

local function worker(h,x,streams,t)
    local w=x.WorkerStreams[1]
    assert(#x.WorkerStreams==1 and h.matches(w,{process=x.Identity.Worker,Complete=true,Exit=0,Dropped=0})
        and h.integer(w.pid) and h.integer(w.incarnation) and #w.rows==#streams.HostExchanges,"missing complete worker stream")
    local ack=streams.CueAcknowledgements[1]
    local seen,previous,joined={},t-1,false
    for i,r in ipairs(w.rows) do
        local host=streams.HostExchanges[i]
        local key=host.requestId
        assert(h.integer(key) and not seen[key] and host.tick>previous and host.tick<=t+57 and
            h.matches(host,{requestTick=host.tick,workerPid=w.pid,incarnation=w.incarnation,outcome="reply",
                returnedRequestId=key,returnedIncarnation=w.incarnation}) and
            h.matches(r,{sequence=i,kind="worker_completion",schemaVersion=1,pid=w.pid,incarnation=w.incarnation,
                requestTick=host.tick,requestId=h.decimal(key),outcome="reply",steps=1,hits=1}),
            "host and worker exchange association differs")
        if key==ack.requestId then
            assert(ack.tick==host.tick and ack.incarnation==r.incarnation and r.contactAck==1 and
                ack.direction==r.direction and r.direction==(x.Leg=="zero" and 1 or 0),"wrong cue acknowledgement")
            joined=true
        else
            assert(r.contactAck==0 and r.direction==1, "unexpected worker action")
        end
        seen[key],previous=true,host.tick
    end
    assert(joined,"no worker completion for cue")
    streams.WorkerReplies=w.rows
end

function read(p,x,callbacks,full,body)
    local h,t=p.common,x.SegmentAnchorTick
    local oracle=h.policy(x.Leg)
    local streams=journal(h,x,t,p.live)
    for _,role in ipairs({"A","B"}) do
        local who=x["Client"..role]
        assert(h.matches(who,{Run=x.Identity.Run,Session=x.Identity.Session,Complete=true,Exit=0,Dropped=0}) and
            h.admission(x.AuthorityCapture,who,t-4,p.json.purenull),"missing original admission or client closure")
    end
    local a,why=parse_client(h,"A",x.ClientA,t,oracle,p.live)
    if not a then return nil,why end
    local b=parse_client(h,"B",x.ClientB,t,oracle,p.live)
    for i,offer in ipairs(a.offers) do
        assert(x.EligibilityByTarget[h.decimal(offer.target)]==t+i-5,"missing independent eligibility")
    end
    -- The Host cannot observe an original before the confirmation used to author it.
    for _,arrival in ipairs(streams.RawArrivals) do
        if arrival.arrivalKind=="original" then
            local offer=a.offers[arrival.event+1]
            assert(offer and h.integer(arrival.arrivalTick) and arrival.arrivalTick>=offer.tick,
                "original arrival predates its authored confirmation")
        end
    end
    local reason=project_queue(p,x,t,oracle,streams,callbacks,full)
    if reason then return nil,reason end
    coverage(h,x,t,oracle,streams,a,b,body or 7)
    if p.live then p.workers.join(p,x,streams,t)
    else worker(h,x,streams,t) end
    streams.Confirmations,streams.Offers,streams.Outcomes=a.confirmations,a.offers,a.outcomes
    streams.ViewsA,streams.ViewsB,streams.CuesA,streams.CuesB=a.views,b.views,a.cues,b.cues
    return streams
end
