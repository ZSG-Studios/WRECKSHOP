-- Synthetic fixtures exercise the public observation contract only.
-- Producer rows are constructed independently of the projection and verdict.
local function make_capture(h,s,null)
    local t,leg=s.anchor,s.leg
    local rows={{kind="authorityCapture",schemaVersion=1,runId=71,sessionId=72,process=81}}
    local function emit(r)
        r.sequence=#rows
        table.insert(rows,r)
        return r
    end
    local x={Leg=leg,SegmentAnchorTick=t,Identity={Run=71,Session=72,Host=81,Worker=82},
        EligibilityByTarget={},AuthorityCapture=rows,CallbackInventory={}}
    for i,role in ipairs({"A","B"}) do
        x["Client"..role]={Run=71,Session=72,Process=82+i,Peer=90+i,Player=30+i,Epoch=3+i,
            Complete=true,Exit=0,Dropped=0,Lines={}}
        emit({kind="admittedPeer",peer=90+i,player=30+i,epoch=3+i,tick=t-(i==1 and 800 or 30)})
    end
    local a,b=x.ClientA.Lines,x.ClientB.Lines
    table.insert(a,h.snapshot(4,t-788,"None",-100,0,0,"true"))
    table.insert(a,string.format("client_input local_us=2 epoch=4 sequence=1 confirmed_tick=%d target_tick=%d action=take",t-788,t-782))
    table.insert(a,string.format("client_outcome local_us=3 epoch=4 sequence=1 settled_through=1 tick=%d request_id=0 refusal=None",t-782))
    -- Independent release schedule in physical (tick, event, copy) order.
    local releases=leg=="zero" and {{0,0,0},{1,1,0},{2,2,0},{3,3,0},{4,4,0}} or
        {{5,1,0},{5,3,0},{6,1,1},{7,0,0},{8,0,1},{13,4,0}}
    local sources={}
    for event=0,4 do
        x.EligibilityByTarget[h.decimal(t+12+event)]=t+event-4
        local base={kind="gameplayTrial",leg=leg,event=event,action="right",peer=91,player=31,epoch=4,
            inputSequence=event+2,targetTick=t+12+event,formationRef=event+1,occurrenceRef=event+11}
        local ordinal=event==0 and 1 or event+2
        emit(h.clone(base,{eventKind="rawArrival",arrivalOrdinal=ordinal,arrivalTick=t+event,
            provenance="observed",arrivalKind="original"}))
        local source=h.clone(base,{originalArrivalOrdinal=ordinal,sourceTick=t+event,availableTick=t+event})
        sources[event]=source
        emit(h.clone(source,{eventKind="sourceSlot",applicationTick=t+event,applicationOrder=2*event+1}))
        local decision=h.clone(source,{eventKind="decision",decisionTick=t+event,
            applicationTick=t+event,applicationOrder=2*event+2,dropped=leg=="impaired" and event==2,
            plannedOriginal=null,plannedCopy=null})
        for index,release in ipairs(releases) do
            if release[2]==event then
                decision[release[3]==0 and "plannedOriginal" or "plannedCopy"]={
                    releaseOrdinal=index-1,plannedReleaseTick=t+release[1]}
            end
        end
        emit(decision)
        if event==0 then
            emit(h.clone(base,{eventKind="rawArrival",occurrenceRef=31,arrivalOrdinal=2,arrivalTick=t+1,
                provenance="observed",arrivalKind="retry"}))
            emit(h.clone(base,{eventKind="retryDisposition",occurrenceRef=31,arrivalOrdinal=2,originalArrivalOrdinal=1,
                dispositionTick=t+1,disposition="excluded-retry"}))
        end
    end
    for i,entry in ipairs(releases) do
        local tick,copy=t+entry[1],entry[3]
        local key=h.clone(sources[entry[2]],{releaseOrdinal=i-1,copy=copy,plannedReleaseTick=tick,actualReleaseTick=tick})
        emit(h.clone(key,{eventKind="scheduledRelease"}))
        emit(h.clone(key,{eventKind="queued",queueTick=tick,lastCollectedTick=tick-1}))
        local native=emit({kind="host_input_collected",peer=91,player=31,action="right",epoch=4,
            inputSequence=key.inputSequence,targetTick=key.targetTick,collectedTick=tick,collectOrdinal=i+4})
        table.insert(x.CallbackInventory,native.sequence)
        emit(h.clone(key,{eventKind="collected",collectedTick=tick,callbackRef=native.sequence,provenance="observed",
            applicationTick=tick,applicationOrder=i+19,priorCallbackStatus=i==1 and "noneObserved" or "observed",
            priorCallbackApplicationOrder=i>1 and i+18 or nil}))
        emit(h.clone(key,{eventKind="queueDisposition",dispositionTick=tick,disposition=copy==1 and "coalesced" or "selected"}))
    end
    local cue=t+(leg=="zero" and 16 or 17)
    local direction=leg=="zero" and 1 or 0
    local pos=-100
    for offset=0,57 do
        local tick=t+offset
        if offset>=12 and offset<=16 and not (leg=="impaired" and offset==14) then pos=pos+10 end
        local hits=tick>=cue-1 and 1 or 0
        emit({kind="laneCommit",tick=tick,snapshotStatus="observed",began=tick==cue-1,
            snapshot={bodyId=7,owner=31,positionMm={pos,0,0},revision=1,contacts=hits}})
        table.insert(a,h.snapshot(4,tick,31,pos,1,hits,"false"))
        table.insert(b,h.snapshot(5,tick,31,pos,1,hits,offset==0 and "true" or "false"))
        if offset<5 then
            table.insert(a,string.format("client_input local_us=%d epoch=4 sequence=%d confirmed_tick=%d target_tick=%d action=right",
                offset+3,offset+2,tick,tick+12))
        end
        if tick==cue then
            emit({kind="worker",tick=tick,requestTick=tick,requestId=55,incarnation=6,workerPid=302,
                outcome="reply",returnedRequestId=55,returnedIncarnation=6})
            emit({kind="validatedWorkerReply",tick=tick,requestId=55,incarnation=6,direction=direction,
                contactAck=true,contact={bodyId=7,beginTick=tick-1,cueId=16}})
            emit({kind="committedCue",tick=tick,id=16})
            for i,lines in ipairs({a,b}) do
                emit({kind="publishCue",tick=tick,id=16,peer=90+i,epoch=3+i})
                table.insert(lines,string.format("client_cue local_us=19 epoch=%d tick=%d id=16",3+i,tick))
            end
        end
    end
    x.WorkerStreams={{process=82,pid=302,incarnation=6,Complete=true,Dropped=0,Exit=0,
        rows={{kind="worker_completion",schemaVersion=1,sequence=1,requestId="55",requestTick=cue,
            incarnation=6,pid=302,outcome="reply",direction=direction,steps=1,hits=1,contactAck=1}}}}
    local terminal=emit({kind="gameplayTrialEnd",leg=leg,tick=t+57,result="finished",finalTick=t+57})
    emit({kind="hostStop",tick=t+57,appExitCode=0,debt=0,sessionClosed=true,endpointStopped=true,
        workerAtAppExit=true,workerShutdown=true})
    table.insert(rows,{kind="end",complete=true,stopComplete=true,droppedRecords=0,incompleteTicks=0,
        workerTelemetryDrops=0,lastTick=t+57,written=#rows-1,attempted=#rows-1})
    for i=0,6 do
        local event=i<5 and i or 0
        table.insert(a,string.format("client_trial_occurrence event=%d epoch=4 sequence=%d target_tick=%d formation_ref=%d occurrence_ref=%d kind=%s completion_ordinal=Some(%d) result=%s",
            event,event+2,t+12+event,event+1,i<5 and i+11 or i+26,i<5 and "original" or "retry",
            i+1,i==6 and "not_appended" or "appended"))
    end
    for i,lines in ipairs({a,b}) do
        local mode=i==1 and "authored" or "passive"
        local counts=i==1 and "formations=5 occurrences=7 pending=0 not_appended=1" or "formations=0 occurrences=0 pending=0 not_appended=0"
        table.insert(lines,"client_trial_source_end segment_tick="..h.decimal(t).." mode="..mode..
            " ledger=observed app_exit_ok=true pf1_closed=Some(true) "..counts..
            " missing_formations=0 unsubmitted_originals=0 unmatched_rows=0 formation_failures=0 unavailable_pairs=0 unmatched_completions=0 locally_accounted=true")
    end
    return x,terminal
end

function read(lines,identifier)
    local id=identifier or tonumber
    local rows,terminal={},nil
    for index,line in ipairs(lines) do
        if line:find("client_trial_occurrence ",1,true)==1 then
            local e,epoch,seq,target,formation,occurrence,kind,ordinal,result=line:match(
               "^client_trial_occurrence event=(%d+) epoch=(%d+) sequence=(%d+) target_tick=(%d+) formation_ref=(%d+) occurrence_ref=(%d+) kind=(%a+) completion_ordinal=(%S+) result=([%a_]+)$")
            assert(e and not terminal and (kind=="original" or kind=="retry") and
                (ordinal=="None" or ordinal:match("^Some%(%d+%)$")) and
                (result=="appended" or result=="not_appended" or result=="unknown"),"malformed or late occurrence")
            table.insert(rows,{event=tonumber(e),epoch=id(epoch),inputSequence=tonumber(seq),targetTick=tonumber(target),
                formationRef=id(formation),occurrenceRef=id(occurrence),arrivalKind=kind,
                completion=tonumber(ordinal:match("^Some%((%d+)%)$") or ""),outcome=result,line=index})
        elseif line:find("client_trial_source_end ",1,true)==1 then
            assert(not terminal,"repeated local terminal row")
            local tick,mode,state,ok,drained,tail=line:match(
                "^client_trial_source_end segment_tick=(%d+) mode=(%a+) ledger=(%a+) app_exit_ok=(%a+) pf1_closed=(%S+)(.*)$")
            assert(tick and (mode=="authored" or mode=="passive") and (ok=="true" or ok=="false") and
                  (drained=="Some(true)" or drained=="Some(false)" or drained=="None"),"malformed terminal")
            if state=="unavailable" then
                assert(tail=="","unavailable ledger has unexpected fields")
                terminal={unavailable=true}
            else
                local f,n,p,failed,a,b,c,d,e,g,account=tail:match(
                    "^ formations=(%d+) occurrences=(%d+) pending=(%d+) not_appended=(%d+) missing_formations=(%d+) unsubmitted_originals=(%d+) unmatched_rows=(%d+) formation_failures=(%d+) unavailable_pairs=(%d+) unmatched_completions=(%d+) locally_accounted=(%a+)$")
                assert(state=="observed" and f and (account=="true" or account=="false"),"malformed local accounting")
                terminal={rows=rows,line=index,tick=tonumber(tick),mode=mode,app=ok=="true",drained=drained=="Some(true)",
                    formations=tonumber(f),occurrences=tonumber(n),pending=tonumber(p),notAppended=tonumber(failed),
                    losses=(tonumber(a)+tonumber(b)+tonumber(c)+tonumber(d)+tonumber(e)+tonumber(g))>0 and 1 or 0,
                    accounted=account=="true"}
            end
        end
    end
    if terminal and not terminal.unavailable then return terminal end
end

local function close(h,x,streams,finish,s)
    local active,passive=read(x.ClientA.Lines,h.identifier),read(x.ClientB.Lines,h.identifier)
    if not active or not passive or not finish then return "unavailable: Missing selected terminal or local occurrence evidence" end
    for _,r in ipairs({active,passive}) do
        assert(r.tick==s.anchor,"Local selected closure identity differs")
        if not r.app or not r.drained or not r.accounted or r.pending~=0 or r.losses~=0 then
            return "unavailable: Local app, capture or occurrence accounting incomplete"
        end
    end
    assert(active.mode=="authored" and passive.mode=="passive" and passive.formations==0 and
        passive.occurrences==0 and passive.notAppended==0 and #passive.rows==0,"passive B inventory differs")
    assert(h.matches(finish,{Run=x.Identity.Run,Session=x.Identity.Session,HostProcess=x.Identity.Host,
        Leg=x.Leg,Tick=s.anchor+57,Result="finished"}),"selected Host finish identity differs")
    if not h.matches(x.AuthorityCapture[finish.SourceSequence+1],{kind="gameplayTrialEnd",leg=x.Leg,
        tick=s.anchor+57,result="finished"}) then return "unavailable: No original selected Host finish row" end
    assert(active.formations==5 and active.occurrences==#active.rows and active.occurrences<=15,"occurrence inventory incomplete")
    local indexed,origins,completions,formed,seen={},{},{},{},{}
    local last,notAppended=0,0
    for _,r in ipairs(active.rows) do
        local offer=streams.Offers[r.event+1]
        assert(h.integer(r.occurrenceRef) and h.integer(r.formationRef) and not indexed[r.occurrenceRef] and
            r.line>last and r.line<active.line and offer and offer.input==r.inputSequence and offer.target==r.targetTick and
            offer.epoch==r.epoch and offer.sequence<r.line and offer.confirmation<offer.sequence,"local offer lineage differs")
        if r.outcome=="unknown" and not r.completion then return "unavailable: Local append outcome unresolved" end
        assert(r.outcome~="unknown" and h.integer(r.completion) and r.completion<=active.occurrences and
            not completions[r.completion],"unexpected completion ordinal")
        if r.outcome=="not_appended" then notAppended=notAppended+1 end
        if r.arrivalKind=="original" then
            assert(not origins[r.event] and not formed[r.formationRef],"reused local original formation")
            origins[r.event],formed[r.formationRef]=r.formationRef,true
        else
            -- Local rows follow invocation order even when completions finish out of order.
            if not origins[r.event] then return "retry before original invocation" end
            assert(origins[r.event]==r.formationRef,"retry changed formation")
        end
        indexed[r.occurrenceRef],completions[r.completion],last=r,true,r.line
    end
    assert(h.count(origins)==5 and notAppended==active.notAppended,"local terminal totals differ")
    for _,raw in ipairs(streams.RawArrivals) do
        local r=indexed[raw.occurrenceRef]
        if not r or seen[raw.occurrenceRef] or r.outcome~="appended" or
           not h.matches(raw,{event=r.event,arrivalKind=r.arrivalKind,formationRef=r.formationRef,epoch=r.epoch,
                          inputSequence=r.inputSequence,targetTick=r.targetTick}) then
            return "Observed raw occurrence differs from local append"
        end
        seen[raw.occurrenceRef]=true
    end
    for _,r in ipairs(active.rows) do
        if r.outcome=="appended" and not seen[r.occurrenceRef] then
            return "unavailable: Local append lacks its independent raw observation"
        end
    end
    local copies,byOrdinal=0,{}
    for _,raw in ipairs(streams.RawArrivals) do byOrdinal[raw.arrivalOrdinal]=raw end
    for _,r in ipairs(streams.Collected) do
        local raw=byOrdinal[r.originalArrivalOrdinal]
        if not raw or raw.arrivalKind~="original" or raw.formationRef~=r.formationRef or
           raw.occurrenceRef~=r.occurrenceRef or not seen[raw.occurrenceRef] then
            return "Collected release or copy lost its original observed occurrence"
        end
        copies=copies+r.copy
    end
    for role,views in pairs({Host=streams.Authority,A=streams.ViewsA,B=streams.ViewsB}) do
        if #views~=58 or views[58].tick~=s.anchor+57 then return "unavailable: Missing final "..role.." observation" end
    end
    if s.observed then
        assert(h.equal(s.observed,{occurrences=h.count(seen),copies=copies,knownNotAppended=notAppended}),
            "occurrence totals differ")
    end
    return "proved"
end

function reconcile(h,x,streams,finish)
    return close(h,x,streams,finish,{anchor=x.SegmentAnchorTick})
end

local function replace_line(lines,change)
    local at=#lines-change.fromEnd+1
    local first,last=lines[at]:find(change.from,1,true)
    assert(first,"occurrence edit target absent")
    lines[at]=lines[at]:sub(1,first-1)..change.to..lines[at]:sub(last+1)
end

-- Exercise the closed-reader boundaries on fresh synthetic rows. The ordinary
-- joint ledger below remains unchanged, including its original line numbers.
local function joint_boundaries(p,s)
    local h=p.common
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local function refuses(reason,fn)
        local ok,err=pcall(fn)
        assert(not ok and tostring(err):find(reason,1,true),"expected refusal: "..reason)
    end
    local x=make_capture(h,s,p.json.purenull)
    local client=s.leg=="zero" and x.ClientA or x.ClientB
    local before=s.anchor-4
    local declaration={kind="admittedPeer",sequence=1,epoch=client.Epoch,player=client.Player,peer=client.Peer}
    if s.leg=="impaired" then declaration.tick=p.json.purenull end
    local activation=h.clone(declaration,{sequence=2,tick=before-1})
    local function admit(rows) return h.admission(rows,client,before,p.json.purenull) end
    assert(admit({declaration,activation})==activation)
    refuses("missing timed trial activation",function() admit({declaration}) end)
    refuses("repeated trial admission declaration",function() admit({declaration,declaration,activation}) end)
    refuses("wrong or repeated trial admission",function() admit({declaration,activation,activation}) end)
    refuses("wrong or repeated trial admission",function() admit({activation,declaration}) end)
    refuses("wrong or repeated trial admission",function()
        admit({h.clone(declaration,{peer=client.Peer+1}),activation})
    end)
    refuses("invalid trial activation",function() admit({declaration,h.clone(activation,{sequence=1})}) end)
    refuses("invalid trial activation",function() admit({declaration,h.clone(activation,{tick=before})}) end)

    -- Use the same client parser branch as the closed live comparison. Only
    -- the receipt position moves, never the authored cue tick or identity.
    local lines=client.Lines
    local cue,last
    for i,line in ipairs(lines) do
        if line:match("^client_cue ") then cue=i end
        if line:match("^client_observation ") then last=i end
    end
    assert(cue and last and cue<last and h.view(lines[last]).tick==s.finalTick)
    local row=table.remove(lines,cue)
    table.insert(lines,last,row)
    local reader=h.clone(p,{live=true,workers=import("workers",{rootdir=os.scriptdir(),anonymous=true})})
    local function project() return p.projection.read(reader,x,x.CallbackInventory,false) end
    local observed=assert(project(),"cue at final confirmation refused")
    local function challenge(row,key,value,reason)
        local saved=row[key]
        row[key]=value
        refuses(reason,project)
        row[key]=saved
    end
    local first,third=observed.Decisions[1],observed.Decisions[3]
    local plan_error="trial decision plan differs from the selected profile"
    local stamp_error="trial decision source or stamp differs"
    challenge(first.plannedOriginal,"plannedReleaseTick",first.plannedOriginal.plannedReleaseTick+1,plan_error)
    challenge(first,"applicationOrder",observed.SourceSlots[1].applicationOrder,stamp_error)
    challenge(first,"applicationTick",first.decisionTick+1,stamp_error)
    challenge(observed.Collected[1],"applicationOrder",observed.Decisions[5].applicationOrder,stamp_error)
    challenge(third,"action","left","wrong trial event identity")
    if s.leg=="impaired" then
        assert(third.dropped and third.plannedOriginal==p.json.purenull and third.plannedCopy==p.json.purenull)
        challenge(third,"plannedOriginal",first.plannedOriginal,plan_error)
        challenge(third,"plannedCopy",nil,plan_error)
        challenge(first,"plannedCopy",observed.Decisions[2].plannedCopy,plan_error)
        challenge(first.plannedCopy,"releaseOrdinal",first.plannedOriginal.releaseOrdinal,plan_error)
        local copy=observed.Intake[first.plannedCopy.releaseOrdinal+1]
        assert(copy.copy==1 and copy.occurrenceRef==first.occurrenceRef)
        local original=copy.occurrenceRef
        copy.occurrenceRef=observed.RawArrivals[2].occurrenceRef
        local rejected,why=project()
        assert(not rejected and why=="Trial row lost its actual source formation or occurrence",
            "duplicate accepted retry lineage")
        copy.occurrenceRef=original
    else
        challenge(first,"plannedCopy",first.plannedOriginal,plan_error)
    end
    assert(project(),"restored decision fixture differs")
    local final=h.view(lines[last-1])
    table.insert(lines,last,h.snapshot(client.Epoch,s.finalTick+1,final.owner,final.positionMm[1],
        final.revision,final.contacts,"false"))
    refuses("recipient cue outside confirmation window",project)
end

function run(p,s)
    local h,op=p.common,s.operation
    local x,terminal=make_capture(h,s,p.json.purenull)
    local rows=x.AuthorityCapture
    local streams,why=p.projection.read(p,x,x.CallbackInventory,false)
    assert(streams,why or "missing synthetic projection")
    if s.family=="occurrences" then
        local result,w=p.finish.witness(h,rows,s.leg,s.anchor)
        assert(result=="bound","incomplete unmodified terminal")
        if op=="validates-raw-arrival-actions" then
            assert(close(h,x,streams,w,s)=="proved","unmodified arrival fixture did not close")
            local original,retry=streams.RawArrivals[1],streams.RawArrivals[2]
            assert(original and retry and original.arrivalKind=="original" and retry.arrivalKind=="retry" and
                original.formationRef==retry.formationRef and original.action=="right" and retry.action=="right",
                "missing original and retry arrival actions")
            local pcall=import("lib.lua.pcall",{anonymous=true})
            local function reject_action(arrival,action)
                local saved=arrival.action
                arrival.action=action
                local ok,err=pcall(function() return p.projection.read(p,x,x.CallbackInventory,false) end)
                arrival.action=saved
                assert(not ok and tostring(err):find("wrong trial event identity",1,true),
                    "reader accepted an invalid "..arrival.arrivalKind.." raw arrival action")
            end
            reject_action(original,"left")
            reject_action(original,nil)
            reject_action(retry,"left")
            reject_action(retry,nil)
            return "invalid raw arrival actions refused"
        elseif op=="retry-before-original" then
            local lines=x.ClientA.Lines
            assert(close(h,x,streams,w,s)=="proved","unmodified local occurrence fixture did not close")
            local attempts=h.filter(read(lines,h.identifier).rows,"event",0)
            local original,retry=attempts[1],attempts[2]
            assert(original and retry and original.arrivalKind=="original" and retry.arrivalKind=="retry" and
                original.formationRef==retry.formationRef and original.line<retry.line,
                "missing ordered original and retry fixture")
            lines[original.line],lines[retry.line]=lines[retry.line],lines[original.line]
        elseif s.changes then
            for _,change in ipairs(s.changes) do replace_line(x.ClientA.Lines,change) end
        elseif op=="missing-selected-finish" then w=nil
        elseif op=="ordinary-stop-substitution" then w.SourceSequence=w.SourceSequence+s.sequenceOffset
        elseif op=="missing-final-b" then
            assert(s.keep==57,"unexpected truncation")
            table.remove(streams.ViewsB)
        elseif op=="copy-substituted-with-retry" then
            local copy=h.filter(streams.Collected,"copy",1)[1]
            copy.occurrenceRef=s.occurrenceRef
        else assert(op=="reconciles-originals-retry-and-copies","unknown occurrence case") end
        return close(h,x,streams,w,s)
    end
    assert(s.finalTick==terminal.finalTick,"wrong final observation tick")
    local commit=streams.Authority[58]
    if s.family=="joint" then
        if s.edits then h.edits(terminal,s.edits)
        elseif op=="lost-passive-ledger" then x.ClientB.Lines[#x.ClientB.Lines]=s.terminal
        elseif op=="repeated" then
            assert(s.copies==2,"expected repeated finish")
            table.insert(rows,h.clone(terminal))
        else
            assert(op=="joins-finish-and-local-ledgers","unknown joint case")
            joint_boundaries(p,s)
        end
    elseif op=="array-snapshot-at-finish" then
        assert(p.finish.witness(h,rows,s.leg,s.anchor)=="bound","unmodified final commit fixture did not bind")
        commit.snapshot=p.data.array({commit.snapshot})
    elseif op=="premature-at-finish" then
        local a,b=commit.sequence,terminal.sequence
        rows[a+1],rows[b+1]=terminal,commit
        commit.sequence,terminal.sequence=b,a
        streams,why=p.projection.read(p,x,x.CallbackInventory,false)
        assert(streams,why or "missing premature-finish projection")
    elseif op=="string-commit-sequence-at-finish" then commit.sequence=h.decimal(commit.sequence)
    elseif op=="duplicate-commit-at-finish" then table.insert(rows,terminal.sequence+1,h.clone(commit))
    elseif op=="missing-commit-at-finish" then commit.kind="other"
    else assert(op=="ordered-at-finish","unknown terminal case") end
    local result,w=p.finish.witness(h,rows,s.leg,s.anchor)
    if result~="bound" then return result end
    local verdict=close(h,x,streams,w,s)
    if s.family=="joint" then
        if verdict:find("unavailable:",1,true)==1 then return "unavailable" end
        return verdict
    end
    assert(verdict=="proved" and w.LaneCommitSequence==commit.sequence and w.SourceSequence==terminal.sequence and
         w.FinalTick==terminal.tick,"terminal witness does not close the trial")
    return result
end
