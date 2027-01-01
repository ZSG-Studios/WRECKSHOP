-- Project only completed public role observations. This is a collection, not
-- the independent review. Never derive process events from the authored plan.
local opt={rootdir=os.scriptdir(),anonymous=true}
local observer=import("rejoin_observer",opt)
local sources=import("sources",opt)
local motion=import("review_motion",opt)
local lifetime=import("lifetime",opt)
local aliases={Host="Host",A="A",B="BOriginal",BClean="BReplacement"}

-- Only the newly selected fourteen-step concurrent registry carries passive A.
local function passive_shape(proof,steps,anchor)
    if proof~="concurrent-same-player" or #steps~=14 then return nil end
    local start,baseline,stop=steps[3],steps[4],steps[13]
    assert(start.Action=="Start" and start.Role=="A" and start.Player=="A" and start.Attempt==1 and
        baseline.Action=="Wait" and baseline.Role=="A" and baseline.Signal=="variant-a-first-baseline" and
        ((anchor and baseline.ByTick==anchor+93 and baseline.By==nil) or (not anchor and baseline.By==93)) and
        stop.Action=="Stop" and stop.Role=="A" and stop.Mode=="Clean","wrong passive A registry shape")
    local count=0
    for _,step in ipairs(steps) do if step.Role=="A" then count=count+1 end end
    assert(count==3,"extra passive A registry operation")
    return true
end
local function history(state,roles,frame,native,proof,phases,data)
    local rows,order=data.array(),{}
    local function add(role,kind,id,signal)
        local p=roles[role]
        local row={Role=aliases[role],Kind=kind,Order=#rows+1,Process=p.identity,
            Attempt=p.attempt,EvidenceId=id,Signal=signal}
        table.insert(rows,row)
        return row
    end
    local function status(signal,running)
        assert(type(running)=="boolean","missing original process observation")
        add("B","Barrier","process-state",signal).State=running and "Running" or "Exited"
    end
    local concurrent=proof=="concurrent-same-player"
    for _,event in ipairs(state.Events) do
        local role,name=event.Role,event.Signal
        local p=assert(roles[role])
        assert(event.Attempt==p.attempt and event.Pid==p.pid and event.Capture==p.capture,"different observed attempt")
        if event.Kind=="start" then
            if role=="BClean" and concurrent then status("observed-original-still-live",state.BeforeReplacementLive) end
            local row=add(role,"Started",role=="Host" and "host-process" or "process-start")
            row.Pid,row.StartedAt=p.pid,p.startedAt
            if role~="Host" then
                local prefix=role=="A" and "A" or role=="B" and "Original" or "Replacement"
                order[prefix.."StartOrder"],order[prefix.."Process"]=row.Order,p.identity
            end
        elseif event.Kind=="stop" then
            assert(event.Mode==p.stop,"different observed stop")
            if role=="B" and concurrent and state.BeforeCleanupLive then status("original-stop-state",true) end
            local row=add(role,"Exited","process-exit")
            row.ExitKind,row.ExitCode,row.ExitedAt=event.Mode,p.exit,p.exitedAt
            if role=="B" then
                order.OriginalExitOrder,order.OriginalExitKind=row.Order,row.ExitKind
                if not concurrent then
                    assert(p.stop=="Crash" and p.stopDiagnostics.verdict=="crash-exit" and p.exit~=0)
                    status("observed-crash-exit",false)
                elseif not state.BeforeCleanupLive then status("original-stop-state",state.BeforeCleanupLive) end
            end
        else
            assert(event.Kind=="barrier" and sources.pin(event.Sha256) and p.barriers[name]==event.Sha256)
            if name=="replacement-attempt" then
                local row=add(role,"Presented",frame.EvidenceId)
                order.ReplacementAttemptOrder=row.Order
                local last=state.Rows[#state.Rows]
                if concurrent then assert(last.Kind=="OriginalLive" and last.HasExited==false)
                else assert(state.Rows[1].Kind=="OriginalExited" and state.Rows[1].HasExited==true) end
                row.OriginalWasLive=concurrent
            elseif name~="variant-original-first-baseline" and name~="variant-replacement-final-recipient" then
                local sample=assert(phases[name])
                local row=add(role,"Barrier",event.Sha256,name)
                row.Tick=sample.tick
                if role~="Host" then
                    row.EvidenceId=p.log..":"..sample.line
                    row.Epoch=p.baselineEpoch
                elseif sample==native then row.Sequence=sample.admitted.sequence end
            end
        end
    end
    return rows,order
end

function read_client_capture(read,data,proof,role,original)
    local crash=proof=="crash-rejoin-inside-timeout" or proof=="crash-rejoin-moving-owner"
    return sources.rejoin_capture(read(original.trace),data,role,original,crash)
end

function compose(ctx,input,l,roles,retained,plan,data)
    local state=assert(ctx.rejoinObserved,"missing independent launcher observations")
    local proof=input.variant
    local host,old,new=roles.Host,roles.B,roles.BClean
    local crash=proof=="crash-rejoin-inside-timeout" or proof=="crash-rejoin-moving-owner"
    local passive_a=passive_shape(proof,plan.Steps,plan.AnchorTick)
    assert(passive_shape(proof,input.registry.Variants[proof].steps)==passive_a,"registry and materialized passive A differ")
    if passive_a then
        assert(not input.registry.Variants[proof].scripts.A and not plan.Scripts.A and
            not plan.Steps[3].Script and not plan.Steps[3].ScriptSha256,"passive concurrent A has a script")
    end
    local has_a=crash or passive_a==true
    assert(l.mode=="RejoinVariant" and #l.processes==(has_a and 4 or 3) and (roles.A~=nil)==has_a and host and old and new and
        plan.Variant==proof and plan.ProofId==proof and plan.TimeoutSeconds==10 and
        input.registry.TimeoutSeconds==10 and sources.pin(input.variantRegistrySha256))
    local function read(name)
        return sources.read(path.join(ctx.work_dir,"logs",name),assert(l.logSha256[name]))
    end
    local raw,pin=read(host.authority)
    local journal=sources.journal(raw,data,l.sessionId,host.identity,true)
    local phases=retained.phases
    local index=0
    for _,event in ipairs(state.Events) do
        if event.Kind=="barrier" then
            index=index+1
            local file=path.join(ctx.work_dir,"daybreak-barrier-"..index..".json")
            local bytes=sources.read(file,assert(event.Sha256))
            local barrier=data.decode(bytes,"original rejoin barrier")
            local sample=assert(phases[event.Signal])
            assert(barrier.schemaVersion==1 and barrier.name==event.Signal and barrier.role==event.Role and
                barrier.pid==event.Pid and barrier.attempt==event.Attempt and barrier.capture==event.Capture and
                barrier.run==l.sessionId and barrier.session==l.sessionId and barrier.identity==roles[event.Role].identity and
                barrier.source.originalRef==sample.originalRef and barrier.source.originalRaw==sample.originalRaw,
                "different rejoin barrier source")
        end
    end
    local signal=proof=="concurrent-same-player" and "overlap-retired-old-generation" or
        "replacement-retired-old-peer-before-timeout"
    local native=assert(phases[signal])
    local a,r,b=native.original,native.retired,native.admitted
    assert(native.kind=="original-native-replacement" and a.epoch==old.baselineEpoch and b.epoch==new.baselineEpoch)
    local binding={Run=l.sessionId,Session=l.sessionId,Host=host.identity,OldProcess=old.identity,NewProcess=new.identity,
        OldPeer=a.peer,NewPeer=b.peer,OldEpoch=a.epoch,NewEpoch=b.epoch,Player=a.player,
        ClockInstance=a.clockInstance,ClockEpoch=a.clockEpoch}
    local claim={Schema=2,Domain="native-binary64-seconds"}
    for _,k in ipairs({"OriginalRef","RetirementRef","AdmissionRef","DeadlineBits","RetirementBits","AdmissionBits"}) do
        claim[k]=assert(native.native[k])
    end
    local expiry={Claim=claim,Binding=binding,JournalSha256=pin}
    local original=assert(journal.admissions[a.epoch],"missing original admission in closed journal")
    local retirement=assert(journal.retired[a.epoch],"missing original retirement in closed journal")
    local replacement=assert(journal.admissions[b.epoch],"missing replacement admission in closed journal")
    motion.verify_native(expiry,original,retirement,replacement,sources,true)
    -- The native verdict binds the timer and references. Bind the other
    -- barrier fields to the same journal rows before publishing the collection.
    assert(a.tick==original.tick and r.reason==retirement.reason
        and r.sequence==retirement.sequence and r.tick==retirement.tick and r.elapsedNs==retirement.elapsedNs
        and b.sequence==replacement.sequence and b.tick==replacement.tick and b.elapsedNs==replacement.elapsedNs,
        "replacement barrier differs from closed authority journal")
    local presentation=assert(phases["replacement-attempt"])
    local drawn,base=presentation.frame,presentation.baseline
    assert(presentation.kind=="original-replacement-frame" and drawn.process==new.identity and
        presentation.tick<=l.anchorTick+210 and data.decode(base.epoch,"replacement epoch")==new.baselineEpoch)
    local frame={Process=new.identity,Attempt=new.attempt,Epoch=new.baselineEpoch,Tick=presentation.tick,
        Frame=tonumber(drawn.frame),BaselineTick=base.tick,BaselineLine=base.line,ExtractionLine=drawn.extractionLine,
        ReadbackLine=drawn.readbackLine,EvidenceId="replacement-frame-"..drawn.frame.."-line-"..drawn.readbackLine}
    local observed=observer.project(state,proof,l.runId,l.sessionId,roles,frame,new.barriers["replacement-attempt"])
    local exit,exit_sha
    if crash then
        local bytes
        bytes,exit_sha=sources.read(path.join(ctx.work_dir,"B","exit.json"),assert(old.exitSha256))
        exit=data.decode(bytes,"original B supervisor exit")
        local row=observed.Rows[1]
        row.exitObservedQpc,row.exitQpcHz=exit.exitObservedQpc,exit.exitQpcHz
        if proof=="crash-rejoin-moving-owner" then
            lifetime.moving_exit(row,exit,old,journal.commits[l.anchorTick+150],l.anchorTick)
        end
    end
    local timing=assert(ctx.launch_record.replacementTiming.BClean,"missing replacement acquisition")
    local terminal=sources.read(path.join(ctx.work_dir,"BClean","terminal.json"),new.terminal_sha256:upper())
    observed.Acquisition=observer.acquisition(state,new,timing,data.decode(terminal,"replacement terminal"))
    local events,order=history(state,roles,frame,native,proof,phases,data)
    local function publish(name,value)
        local file=path.join(ctx.work_dir,name)
        data.write(file,value)
        return hash.sha256(file):upper()
    end
    local collection={SchemaVersion=1,ProofId=proof,RunId=l.runId,HostProcess=host.identity,AnchorTick=l.anchorTick,
        MaterializedPlan=l.materializedPlan,MaterializedPlanSha256=l.materializedPlanSha256,
        RegistrySha256=input.variantRegistrySha256,Processes=l.processes,Events=events,Lifecycle=order,Phases=l.phases,
        ObserverSha256=publish("rejoin-observer.json",observed),NativeExpiry=expiry,NativeStatus="before",
        HostReplacement={OriginalProcess=old.identity,ReplacementProcess=new.identity,HostProcess=host.identity,
            OriginalEpoch=a.epoch,OriginalPeer=a.peer,OriginalTick=a.tick,ReplacementEpoch=b.epoch,
            ReplacementPeer=b.peer,Player=a.player,ClockInstance=a.clockInstance,ClockEpoch=a.clockEpoch,
            Reason=r.reason,RetirementSequence=r.sequence,RetirementTick=r.tick,RetiredAtNs=r.elapsedNs,
            ActivationSequence=b.sequence,ActivationTick=b.tick,ActivatedAtNs=b.elapsedNs,
            EvidenceId=host.barriers[signal],Claim=claim},CollectionComplete=true}
    local logs,captures={},{}
    for _,role in ipairs(has_a and {"A","B","BClean"} or {"B","BClean"}) do
        logs[role]=sources.lines(read(roles[role].log))
        captures[role]=read_client_capture(read,data,proof,role,roles[role])
    end
    if proof=="crash-rejoin-inside-timeout" then
        lifetime.verify(proof,observed,roles,logs,captures,collection,exit,journal,exit_sha)
    else
        local _,_,_,a_final=lifetime.verify(proof,observed,roles,logs,captures,collection,nil,nil,nil,passive_a)
        if passive_a then
            assert(a_final,"missing verified passive A final snapshot")
            collection.PassiveA,collection.OriginalAFinal=true,a_final
        end
    end
    l.variant,l.variantRegistrySha256=proof,input.variantRegistrySha256
    l.scope,l.evidenceLayer="windows-live-rejoin-variant","rejoin-variant-collection"
    l.variantCollection="rejoin-collection.json"
    l.variantCollectionSha256=publish(l.variantCollection,collection)
end
