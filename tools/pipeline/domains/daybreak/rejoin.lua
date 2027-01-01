-- Same-run public source joins. No process controls or supplied authority claims enter this module.
local null=import("core.base.json",{anonymous=true}).purenull
local function present(value) return value~=nil and value~=null end
local function one(rows,test)
    local found;for _,row in pairs(rows) do if test(row) then assert(not found,"ambiguous original lifecycle occurrence");found=row end end
    return found
end
local function bits(v)
    assert(type(v)=="string" and #v==16 and v:match("^[0-7][0-9A-F]+$") and v:sub(1,3)~="7FF","invalid original native binary64 instant")
    return v
end
local function greater(a,b) return #a>#b or #a==#b and a>b end
local function positive(obs,value)
    if not present(value) then return end
    local digits=obs.decimal(value);assert(digits~="0","original native identity/time is not positive")
    return digits
end
function frame(original,replacement,obs,visual,core,by_tick)
    local rows=obs.client_rows(replacement)
    if not rows then return end
    local baseline=one(rows,function(row) return row.baseline end)
    local drawn=visual.observe(replacement,obs.fields,core)
    if not baseline or not drawn then return end
    local frame_tick=tonumber(drawn.tick:match("^Some%((%d+)%)$"))
    assert(original.baselineEpoch and greater(baseline.epoch,original.baselineEpoch) and
        drawn.epoch=="Some("..baseline.epoch..")" and frame_tick and frame_tick>=baseline.tick and
        drawn.extractionLine>baseline.line and drawn.readbackLine>drawn.extractionLine and
        baseline.tick<=by_tick and frame_tick<=by_tick,"original replacement frame/baseline mismatch or cutoff")
    replacement.replacement_baseline=baseline;replacement.visual=drawn
    return {kind="original-replacement-frame",baseline=baseline,frame=drawn,originalRef=drawn.originalRef,
        originalRaw=drawn.originalRaw,tick=frame_tick,epoch=baseline.epoch}
end
function replacement(original,replacement,obs,presentation,by_tick)
    local epoch=presentation.epoch
    local old=obs.admissions[original.baselineEpoch]
    local admitted=obs.admissions[epoch]
    local retired=one(obs.journal,function(row) return row.kind=="retiredPeer" and obs.decimal(row.epoch)==original.baselineEpoch end)
    if not old or not admitted or not retired then return end
    local player=positive(obs,old.player)
    for _,row in ipairs({old,retired,admitted}) do
        assert(positive(obs,row.peer) and positive(obs,row.player) and positive(obs,row.epoch) and
            type(row.tick)=="number" and row.tick>0 and row.tick%1==0,"original native lifecycle fields unavailable")
    end
    local retired_ns,admitted_ns=positive(obs,retired.elapsedNs),positive(obs,admitted.elapsedNs)
    if not retired_ns or not admitted_ns or not positive(obs,old.clockInstance) or not positive(obs,old.clockEpoch) then return end
    assert(retired.reason=="replacement" and obs.decimal(retired.peer)==obs.decimal(old.peer) and
        obs.decimal(retired.player)==player and obs.decimal(admitted.player)==player and
        obs.decimal(admitted.peer)~=obs.decimal(old.peer) and old.sequence<retired.sequence and retired.sequence<admitted.sequence and
        old.tick<=retired.tick and retired.tick<=admitted.tick and admitted.tick<=by_tick and
        admitted.tick<=presentation.baseline.tick and not greater(retired_ns,admitted_ns),"original native replacement tuple/order differs")
    if present(retired.oldExpiryNs) then
        local expiry=positive(obs,retired.oldExpiryNs)
        assert(greater(expiry,admitted_ns),"original admission outside observed expiry")
    end
    local original_point=old.nativePoint
    if not present(original_point) then return end
    assert(original_point.kind=="event-point" and original_point.retirementRef==null and retired.timeoutSeconds==10,
        "original native admission point or timeout differs")
    local s,r,a=retired.nativeSnapshot,retired.nativePoint,admitted.nativePoint
    if not present(s) or not present(r) or not present(a) then return end
    if s.timerState~="active" then
        assert(not present(s.deadlineBits),"inactive native timer carries a deadline")
        return
    end
    if not present(a.retirementRef) then return end
    assert(s.kind=="in-force-at-retirement" and r.kind=="event-point" and a.kind=="event-point" and
        a.retirementRef==retired.sequence,"missing in-force native timer or actual event point")
    for _,row in ipairs({old,original_point,admitted,s,r,a}) do
        local instance,clock_epoch=positive(obs,row.clockInstance),positive(obs,row.clockEpoch)
        if not instance or not clock_epoch then return end
        assert(instance==obs.decimal(old.clockInstance) and clock_epoch==obs.decimal(old.clockEpoch),
            "original native clock instance/epoch changed")
    end
    if not present(s.deadlineBits) or not present(r.bits) or not present(a.bits) then return end
    local deadline,retirement,admission=bits(s.deadlineBits),bits(r.bits),bits(a.bits)
    local original_bits=bits(original_point.bits)
    local original_ns=positive(obs,old.elapsedNs);if not original_ns then return end
    assert(original_bits<=retirement and not greater(original_ns,retired_ns) and
        retirement<=admission and retirement<deadline and admission<deadline,"replacement outside original exclusive native expiry")
    return {kind="original-native-replacement",original=old,retired=retired,admitted=admitted,
        originalRef=admitted.originalRef,originalRaw=admitted.originalRaw,tick=admitted.tick,
        native={OriginalRef=old.sequence,RetirementRef=retired.sequence,AdmissionRef=admitted.sequence,
            DeadlineBits=deadline,RetirementBits=retirement,AdmissionBits=admission},presentation=presentation}
end
local function observed_owner(state,obs)
    if present(state.owner) then return obs.decimal(state.owner) end
end
-- Retirement releases the lane before that tick commits. The replacement owns
-- nothing until its own take, even though both generations share one player.
local function expected_owner(plan,native,tick,obs)
    if tick<native.retired.tick then return obs.decimal(native.original.player) end
    if tick>=plan.AnchorTick+220 then return obs.decimal(native.admitted.player) end
end
-- One applied input bound to the exact replacement collection and commit.
local function replacement_link(link,new,native,target,action,commit,obs)
    if not present(link.collectedRef) or not present(link.commitRef) then return false end
    local collected=obs.journal[link.collectedRef]
    return collected and collected.kind=="host_input_collected" and
        obs.decimal(link.peer)==obs.decimal(native.admitted.peer) and obs.decimal(link.epoch)==new.baselineEpoch and
        obs.decimal(link.player)==obs.decimal(native.admitted.player) and link.action==action and link.targetTick==target and
        obs.decimal(link.commitRef)==obs.decimal(commit.sequence) and
        obs.decimal(collected.peer)==obs.decimal(link.peer) and obs.decimal(collected.epoch)==obs.decimal(link.epoch) and
        obs.decimal(collected.player)==obs.decimal(link.player) and obs.decimal(collected.inputSequence)==obs.decimal(link.inputSequence) and
        obs.decimal(collected.collectOrdinal)==obs.decimal(link.collectOrdinal) and collected.action==link.action and
        collected.targetTick==target
end
-- The shared player ID cannot tell the generations apart. This link does.
local function replacement_take(plan,new,native,obs)
    local target=plan.AnchorTick+220
    local commit=assert(obs.commits[target],"original replacement take commit missing")
    local link=assert(one(obs.links,function(row) return row.tick==target and not present(row.requestId) end),
        "original replacement take observation missing")
    assert(replacement_link(link,new,native,target,"take",commit,obs) and not present(link.beforeOwner) and
        present(link.afterOwner) and obs.decimal(link.afterOwner)==obs.decimal(native.admitted.player),
        "original rejoin ownership is not the exact replacement take")
end
function effect(plan,new,original,native,final,obs)
    local moves=0
    local target=plan.AnchorTick+240
    assert(original.tick<native.retired.tick and native.retired.tick<plan.AnchorTick+220,
        "original rejoin retirement is outside the owned interval")
    for tick=original.tick,final.tick do
        local commit=assert(obs.commits[tick],"original rejoin native commit missing")
        local moving=tick==target
        local expected=tick>=target and plan.Expected.MoveXmm or plan.Expected.OriginalXmm
        assert(#commit.snapshot.positionMm==3 and commit.snapshot.positionMm[1]==expected and
            obs.decimal(commit.snapshot.bodyId)==original.bodyId and
            commit.snapshot.contacts==plan.Expected.BaselineHits,"original rejoin trajectory differs")
        assert(observed_owner(commit.snapshot,obs)==expected_owner(plan,native,tick,obs),
            "original rejoin owner sequence differs at "..tick)
        if commit.beforeXMm~=commit.afterXMm then
            assert(moving and commit.beforeXMm==plan.Expected.OriginalXmm and commit.afterXMm==plan.Expected.MoveXmm and
                commit.committedDirection==1 and present(commit.requestId),"extra or wrong-generation original movement")
            moves=moves+1
        else
            assert(not moving and commit.beforeXMm==expected and not present(commit.requestId) and not present(commit.committedDirection),
                "original rejoin retained an unexpected movement request")
        end
    end
    assert(moves==1,"original rejoin did not apply exactly one authored displacement")
    local commit=assert(obs.commits[target]);local applied=0
    for _,link in ipairs(obs.links) do
        if link.tick==target and present(link.requestId) then
            assert(present(link.collectedRef) and present(link.commitRef),"original applied movement lineage unavailable")
            assert(replacement_link(link,new,native,target,"right",commit,obs) and
                obs.decimal(link.requestId)==obs.decimal(commit.requestId),
                "original rejoin movement is not the exact replacement collection/commit")
            applied=applied+1
        end
    end
    assert(applied==1,"original replacement same-call movement observation missing or ambiguous")
    replacement_take(plan,new,native,obs)
    return moves
end
-- A is an independently admitted passive recipient, not a substitute owner.
local function crash_a(plan,records,phases,obs,native)
    if plan.Variant~="crash-rejoin-inside-timeout" then return end
    local host,a,old,new=assert(records.Host),assert(records.A),assert(records.B),assert(records.BClean)
    local baseline=assert(phases["variant-a-first-baseline"],"original A baseline absent")
    assert(a.attempt==1 and a.run==host.run and a.session==host.session and
        a.identity~=host.identity and a.identity~=old.identity and a.identity~=new.identity and
        a.baselineEpoch and a.baselineEpoch~=old.baselineEpoch and a.baselineEpoch~=new.baselineEpoch and
        baseline.process==a.identity and baseline.baseline and baseline.epoch==a.baselineEpoch and
        baseline.tick<=plan.AnchorTick+93,"original passive A occurrence differs")
    local rows=assert(obs.client_rows(a,true),"original A closed observations absent")
    assert(a.capture_header and a.capture_end and a.stop_mode=="Clean" and a.stdoutSha256 and a.sourceSha256,
        "original A clean capture closure absent")
    local admission=assert(obs.admissions[a.baselineEpoch],"original A admission absent")
    local player=positive(obs,admission.player)
    assert(player and player~=obs.decimal(native.original.player) and player~=obs.decimal(native.admitted.player) and
        obs.decimal(admission.peer)~=obs.decimal(native.original.peer) and
        obs.decimal(admission.peer)~=obs.decimal(native.admitted.peer) and
        admission.tick<=baseline.tick and admission.sequence<native.original.sequence and obs.journal[admission.sequence]==admission,
        "original A identity aliases B or lacks retained admission")
    local snapshots={}
    for _,offset in ipairs({94,254}) do
        local sample=assert(one(rows,function(row) return row.tick==plan.AnchorTick+offset end),
            "original A registered snapshot missing")
        local commit=assert(obs.commits[sample.tick],"original A Host snapshot missing")
        local state=commit.snapshot
        assert(sample.process==a.identity and sample.epoch==a.baselineEpoch and
            sample.bodyId==obs.decimal(state.bodyId) and sample.owner==obs.decimal(state.owner) and
            sample.owner==obs.decimal(native.original.player) and sample.contacts==state.contacts and
            sample.revision==obs.decimal(state.revision) and #sample.positionMm==3 and #state.positionMm==3 and
            obs.journal[commit.sequence]==commit,"original A/Host registered snapshot differs")
        for i=1,3 do assert(sample.positionMm[i]==state.positionMm[i],"original A position differs") end
        snapshots[#snapshots+1]={Tick=sample.tick,OriginalRef=sample.originalRef,OriginalRaw=sample.originalRaw,
            HostRef=commit.originalRef,HostSequence=commit.sequence}
    end
    for _,sample in ipairs(rows) do assert(sample.epoch==a.baselineEpoch,"original A changed epoch") end
    for _,link in ipairs(obs.links) do
        assert(obs.decimal(link.epoch)~=a.baselineEpoch,"passive A submitted an applied movement input")
    end
    return {Process=a.identity,Epoch=a.baselineEpoch,Player=admission.player,Peer=admission.peer,
        AdmissionRef=admission.originalRef,AdmissionSequence=admission.sequence,
        BaselineRef=baseline.originalRef,BaselineRaw=baseline.originalRaw,Snapshots=snapshots,
        ALog={Path=a.stdout,Sha256=a.stdoutSha256},ACapture={Path=a.capture,Sha256=a.sourceSha256}}
end

function verify(plan,records,phases,obs)
    local old,new=assert(records.B),assert(records.BClean)
    local original=assert(phases["original-holds-after-entry"])
    local baseline=assert(phases["replacement-first-baseline"])
    local final=assert(phases[plan.Variant=="concurrent-same-player" and "variant-replacement-final-recipient" or "replacement-moves-once"])
    local native=assert(phases[plan.Variant=="concurrent-same-player" and "overlap-retired-old-generation" or "replacement-retired-old-peer-before-timeout"])
    local presentation=assert(phases["replacement-attempt"])
    assert(old.attempt==1 and new.attempt==2 and old.identity~=new.identity and original.process==old.identity and
        baseline.process==new.identity and final.process==new.identity and original.epoch==old.baselineEpoch and
        baseline.epoch==new.baselineEpoch and final.epoch==new.baselineEpoch and
        presentation.baseline.originalRef==baseline.originalRef and presentation.baseline.originalRaw==baseline.originalRaw,
        "original rejoin occurrences or role capture association differ")
    assert(original.positionMm[1]==plan.Expected.OriginalXmm and original.contacts==plan.Expected.OriginalHits and
        baseline.positionMm[1]==plan.Expected.BaselineXmm and baseline.contacts==plan.Expected.BaselineHits and
        final.positionMm[1]==plan.Expected.MoveXmm and final.contacts==plan.Expected.BaselineHits and
        original.bodyId==baseline.bodyId and baseline.bodyId==final.bodyId and baseline.tick>=native.admitted.tick and
        baseline.epoch==obs.decimal(native.admitted.epoch),"original rejoin fixture outcomes or generation differ")
    assert(original.owner==obs.decimal(native.original.player) and baseline.owner==nil and
        final.owner==obs.decimal(native.admitted.player),"original rejoin owner sequence differs")
    for _,sample in ipairs({original,baseline,final}) do
        local row=assert(obs.commits[sample.tick]);local state=row.snapshot
        assert(obs.decimal(state.bodyId)==sample.bodyId and observed_owner(state,obs)==sample.owner and
            #state.positionMm==3 and #sample.positionMm==3 and state.contacts==sample.contacts and
            obs.decimal(state.revision)==sample.revision,"original rejoin Host/recipient snapshot differs")
        for i=1,3 do assert(state.positionMm[i]==sample.positionMm[i],"original rejoin Host/recipient position differs") end
    end
    local moves=effect(plan,new,original,native,final,obs)
    for _,sample in ipairs(obs.client_rows(new,true)) do assert(sample.epoch==new.baselineEpoch,"replacement recipient changed epoch") end
    local raw=io.readfile(new.stdout,{encoding="binary"});local cues=0
    for line in raw:gmatch("([^\n]*)\n") do if line:match("^client_cue ") then cues=cues+1 end end
    assert(cues==plan.Expected.NewCueCount,"replacement received an unregistered historical cue")
    local original_a=crash_a(plan,records,phases,obs,native)
    if original_a then records.A.rejoin_witness=original_a end
    return {status="original-rejoin-sources-retained",native=native.originalRef,presentation=presentation,
        originalStop=old.stop,replacementStop=new.stop,appliedDisplacements=moves,originalA=original_a}
end
-- Optional sufficient causal bound, NOT the launcher stop-return tick or an interpolated clock.
-- Admission may legitimately occur through +210; absence here must not add a +150 admission deadline.
function post_stop_host(plan,records,obs,earlier)
    assert(plan.Variant=="crash-rejoin-inside-timeout" and type(earlier)=="function",
        "unselected B-held post-stop witness")
    local host,old,new=assert(records.Host),assert(records.B),assert(records.BClean)
    local exited,started=assert(old.stop),assert(new.stop)
    assert(host.authority_header and host.authority_end and old.run==host.run and new.run==host.run and
        old.session==host.session and new.session==host.session and old.identity~=new.identity and
        old.stop_mode=="Crash" and exited.verdict=="crash-exit" and old.attempt==1 and new.attempt==2 and
        exited.capture==old.native_capture and started.capture==new.native_capture and
        exited.terminalSha256==old.terminalSha256 and started.terminalSha256==new.terminalSha256,
        "original post-stop process custody differs")
    local oldLife,newLife=assert(exited.lifetime),assert(started.lifetime)
    assert(earlier(oldLife.created,oldLife.exited) and earlier(oldLife.exited,newLife.created),
        "original exit did not precede actual replacement creation")
    local admitted=assert(obs.admissions[new.baselineEpoch])
    local original=assert(obs.admissions[old.baselineEpoch])
    assert(obs.journal[admitted.sequence]==admitted and admitted.sequence>original.sequence and
        obs.decimal(admitted.player)==obs.decimal(original.player) and
        obs.decimal(admitted.peer)~=obs.decimal(original.peer),"original native replacement identity differs")
    local witness
    for _,row in pairs(obs.commits) do
        if row.tick>=admitted.tick and row.tick<plan.AnchorTick+150 and row.sequence>admitted.sequence and
            obs.journal[row.sequence]==row and (not witness or row.sequence<witness.sequence) then witness=row end
    end
    if not witness then return nil end -- no claim; independent original cutoff evidence remains mandatory
    return {Kind="exit-before-replacement-creation-before-admission-before-Host-commit",
        HostProcess=host.identity,Run=host.run,Session=host.session,OriginalProcess=old.identity,
        ReplacementProcess=new.identity,OriginalTerminalSha256=old.terminalSha256,
        ReplacementTerminalSha256=new.terminalSha256,OriginalExitedAt=oldLife.exited,
        ReplacementCreatedAt=newLife.created,AdmissionRef=admitted.originalRef,AdmissionSequence=admitted.sequence,
        HostRef=witness.originalRef,HostSequence=witness.sequence,HostTick=witness.tick}
end
-- Project only facts already retained by the original native reader. This is
-- NOT a rejoin-collection.json: the independent launcher observer and complete
-- event/lifecycle ordering remain mandatory and cannot be inferred here.
function native_sources(plan,records,phases,obs)
    assert(plan.Mode=="RejoinVariant" and (plan.Variant=="crash-rejoin-inside-timeout" or
        plan.Variant=="concurrent-same-player" or plan.Variant=="crash-rejoin-moving-owner"),"unselected original rejoin projection")
    local host,old,new=assert(records.Host),assert(records.B),assert(records.BClean)
    assert(host.authority_header and host.authority_end and host.run==host.session and
        old.run==host.run and old.session==host.session and new.run==host.run and new.session==host.session and
        old.attempt==1 and new.attempt==2 and host.identity~=old.identity and host.identity~=new.identity and
        old.identity~=new.identity,"closed original rejoin sources unavailable")
    local name=plan.Variant=="concurrent-same-player" and "overlap-retired-old-generation" or
        "replacement-retired-old-peer-before-timeout"
    local retained=assert(phases[name],"original native replacement phase missing")
    local actual=assert(replacement(old,new,obs,assert(phases["replacement-attempt"]),plan.AnchorTick+210),
        "original native replacement evidence unavailable")
    assert(retained.original==actual.original and retained.retired==actual.retired and retained.admitted==actual.admitted,
        "replacement projection substituted its original journal occurrences")
    local before,retired,admitted=actual.original,actual.retired,actual.admitted
    assert(obs.journal[before.sequence]==before and obs.journal[retired.sequence]==retired and
        obs.journal[admitted.sequence]==admitted,"native projection does not use original journal rows")
    local claim={Schema=2,Domain="native-binary64-seconds",OriginalRef=before.sequence,RetirementRef=retired.sequence,
        AdmissionRef=admitted.sequence,DeadlineBits=actual.native.DeadlineBits,
        RetirementBits=actual.native.RetirementBits,AdmissionBits=actual.native.AdmissionBits}
    local binding={Run=host.run,Session=host.session,Host=host.identity,OldProcess=old.identity,NewProcess=new.identity,
        ClockInstance=before.clockInstance,ClockEpoch=before.clockEpoch,Player=before.player,
        OldPeer=before.peer,NewPeer=admitted.peer,OldEpoch=before.epoch,NewEpoch=admitted.epoch}
    local host_replacement={OriginalProcess=old.identity,ReplacementProcess=new.identity,HostProcess=host.identity,
        OriginalEpoch=before.epoch,OriginalPeer=before.peer,OriginalTick=before.tick,
        ReplacementEpoch=admitted.epoch,ReplacementPeer=admitted.peer,Player=before.player,
        ClockInstance=before.clockInstance,ClockEpoch=before.clockEpoch,Reason=retired.reason,
        RetirementSequence=retired.sequence,RetirementTick=retired.tick,RetiredAtNs=retired.elapsedNs,
        ActivationSequence=admitted.sequence,ActivationTick=admitted.tick,ActivatedAtNs=admitted.elapsedNs,
        EvidenceId=admitted.originalRef,Claim=claim}
    return {ProofId=plan.Variant,NativeStatus="before",
        NativeExpiry={Binding=binding,Claim=claim,JournalSha256=hash.sha256(host.authority):upper()},
        HostReplacement=host_replacement,
        OriginalA=plan.Variant=="crash-rejoin-inside-timeout" and
            assert(assert(records.A).rejoin_witness,"closed original A witness absent") or nil}
end

-- Exact source locator used by session.lifetime.presentation; this is only a
-- retained frame reference, never an observation of process liveness or time.
function frame_reference(records,phases,obs)
    local old,new=assert(records.B),assert(records.BClean)
    local presented=assert(phases["replacement-attempt"])
    local baseline,drawn=assert(presented.baseline),assert(presented.frame)
    assert(new.replacement_baseline==baseline and new.visual==drawn and baseline.process==new.identity and
        new.attempt==2 and old.identity~=new.identity and drawn.process==new.identity and
        presented.originalRef==drawn.originalRef and presented.originalRaw==drawn.originalRaw and
        drawn.extractionLine>baseline.line and drawn.readbackLine>drawn.extractionLine,
        "original replacement frame sources differ")
    local frame=tonumber(drawn.frame)
    assert(type(drawn.frame)=="string" and drawn.frame:match("^[1-9]%d*$") and frame and
        frame<=9007199254740991 and string.format("%.0f",frame)==drawn.frame,
        "original replacement frame counter is not lossless")
    local tick=tonumber(drawn.tick:match("^Some%((%d+)%)$"))
    assert(tick and tick==presented.tick and tick>=baseline.tick and drawn.epoch=="Some("..baseline.epoch..")",
        "original replacement frame confirmation differs")
    return {Process=new.identity,Attempt=new.attempt,Epoch=obs.data.decode(baseline.epoch,"original frame epoch"),
        BaselineTick=baseline.tick,Tick=tick,Frame=frame,BaselineLine=baseline.line,
        ExtractionLine=drawn.extractionLine,ReadbackLine=drawn.readbackLine,
        EvidenceId="replacement-frame-"..drawn.frame.."-line-"..drawn.readbackLine}
end