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
    local s,r,a=retired.nativeSnapshot,retired.nativePoint,admitted.nativePoint
    if not present(s) or not present(r) or not present(a) then return end
    if s.timerState~="active" then
        assert(not present(s.deadlineBits),"inactive native timer carries a deadline")
        return
    end
    if not present(a.retirementRef) then return end
    assert(s.kind=="in-force-at-retirement" and r.kind=="event-point" and a.kind=="event-point" and
        a.retirementRef==retired.sequence,"missing in-force native timer or actual event point")
    for _,row in ipairs({s,r,a}) do
        local instance,clock_epoch=positive(obs,row.clockInstance),positive(obs,row.clockEpoch)
        if not instance or not clock_epoch then return end
        assert(instance==obs.decimal(old.clockInstance) and clock_epoch==obs.decimal(old.clockEpoch),
            "original native clock instance/epoch changed")
    end
    if not present(s.deadlineBits) or not present(r.bits) or not present(a.bits) then return end
    local deadline,retirement,admission=bits(s.deadlineBits),bits(r.bits),bits(a.bits)
    assert(retirement<=admission and retirement<deadline and admission<deadline,"replacement outside original exclusive native expiry")
    return {kind="original-native-replacement",original=old,retired=retired,admitted=admitted,
        originalRef=admitted.originalRef,originalRaw=admitted.originalRaw,tick=admitted.tick,
        native={OriginalRef=old.sequence,RetirementRef=retired.sequence,AdmissionRef=admitted.sequence,
            DeadlineBits=deadline,RetirementBits=retirement,AdmissionBits=admission},presentation=presentation}
end
function effect(plan,new,original,native,final,obs)
    local owner=obs.decimal(native.original.player)
    local moves=0
    local target=plan.AnchorTick+240
    for tick=original.tick,final.tick do
        local commit=assert(obs.commits[tick],"original rejoin native commit missing")
        local moving=tick==target
        local expected=tick>=target and plan.Expected.MoveXmm or plan.Expected.OriginalXmm
        assert(#commit.snapshot.positionMm==3 and commit.snapshot.positionMm[1]==expected and
            obs.decimal(commit.snapshot.bodyId)==original.bodyId and obs.decimal(commit.snapshot.owner)==owner and
            commit.snapshot.contacts==plan.Expected.BaselineHits,"original rejoin trajectory differs")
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
            local collected=obs.journal[link.collectedRef]
            assert(collected and collected.kind=="host_input_collected" and
                obs.decimal(link.peer)==obs.decimal(native.admitted.peer) and obs.decimal(link.epoch)==new.baselineEpoch and
                obs.decimal(link.player)==owner and link.action=="right" and link.targetTick==target and
                obs.decimal(link.requestId)==obs.decimal(commit.requestId) and obs.decimal(link.commitRef)==obs.decimal(commit.sequence) and
                obs.decimal(collected.peer)==obs.decimal(link.peer) and obs.decimal(collected.epoch)==obs.decimal(link.epoch) and
                obs.decimal(collected.player)==obs.decimal(link.player) and obs.decimal(collected.inputSequence)==obs.decimal(link.inputSequence) and
                obs.decimal(collected.collectOrdinal)==obs.decimal(link.collectOrdinal) and collected.action==link.action and
                collected.targetTick==target,
                "original rejoin movement is not the exact replacement collection/commit")
            applied=applied+1
        end
    end
    assert(applied==1,"original replacement same-call movement observation missing or ambiguous")
    return moves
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
    local owner=obs.decimal(native.original.player)
    assert(original.owner==owner and baseline.owner==owner and final.owner==owner,"original rejoin owner changed")
    for _,sample in ipairs({original,baseline,final}) do
        local row=assert(obs.commits[sample.tick]);local state=row.snapshot
        assert(obs.decimal(state.bodyId)==sample.bodyId and obs.decimal(state.owner)==sample.owner and
            #state.positionMm==3 and #sample.positionMm==3 and state.contacts==sample.contacts and
            obs.decimal(state.revision)==sample.revision,"original rejoin Host/recipient snapshot differs")
        for i=1,3 do assert(state.positionMm[i]==sample.positionMm[i],"original rejoin Host/recipient position differs") end
    end
    local moves=effect(plan,new,original,native,final,obs)
    for _,sample in ipairs(obs.client_rows(new,true)) do assert(sample.epoch==new.baselineEpoch,"replacement recipient changed epoch") end
    local raw=io.readfile(new.stdout,{encoding="binary"});local cues=0
    for line in raw:gmatch("([^\n]*)\n") do if line:match("^client_cue ") then cues=cues+1 end end
    assert(cues==plan.Expected.NewCueCount,"replacement received an unregistered historical cue")
    return {status="original-rejoin-sources-retained",native=native.originalRef,presentation=presentation,
        originalStop=old.stop,replacementStop=new.stop,appliedDisplacements=moves}
end