local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- Join the two original client logs to the closed authority journal. The
-- timeout is observed on the native clock, independently of script offsets.
local json=import("core.base.json",{anonymous=true})
local null=json.purenull

local function one(rows,predicate,label)
    local found
    for _,row in ipairs(rows) do
        if predicate(row) then
            assert(not found,"duplicate "..label)
            found=row
        end
    end
    return assert(found,"missing "..label)
end

function verify_native(expiry,old,ret,new,src,require_last_receive)
    local b,c=expiry.Binding,expiry.Claim
    assert(old.kind=="admittedPeer" and ret.kind=="retiredPeer" and new.kind=="admittedPeer" and
        old.sequence<ret.sequence and ret.sequence<new.sequence and ret.reason=="replacement" and
        ret.peer==old.peer and ret.epoch==old.epoch and ret.player==old.player and
        old.peer~=new.peer and old.epoch~=new.epoch and old.player==new.player,"wrong replacement lineage")
    assert(ret.timeoutSeconds==10,"wrong replacement timeout")
    -- An additional Host elapsed-clock observation can contradict the native
    -- witness, but cannot supply it. Never compare elapsedNs to binary64 bits.
    local function earlier(left,right)
        assert(src.positive(left) and src.positive(right),"invalid elapsed observation")
        local x,y=identity.decimal(left),identity.decimal(right)
        return #x<#y or (#x==#y and x<y)
    end
    if ret.oldExpiryNs~=null then
        assert(earlier(new.elapsedNs,ret.oldExpiryNs),"contradictory elapsed expiry")
    end
    assert(c.Schema==2 and c.Domain=="native-binary64-seconds" and c.OriginalRef==old.sequence and
        c.RetirementRef==ret.sequence and c.AdmissionRef==new.sequence,"wrong lifecycle references")
    assert(b.OldPeer==old.peer and b.NewPeer==new.peer and b.OldEpoch==old.epoch and
        b.NewEpoch==new.epoch and b.Player==old.player,"native tuple differs")
    local original,s,r,a=old.nativePoint,ret.nativeSnapshot,ret.nativePoint,new.nativePoint
    assert(type(original)=="table" and original.kind=="event-point" and original.retirementRef==null,
        "missing original admission point or unexpected retirement reference")
    assert(s.kind=="in-force-at-retirement" and s.timerState=="active" and r.kind=="event-point" and
        a.kind=="event-point" and a.retirementRef==ret.sequence,"missing in-force timer or exact event")
    for _,row in ipairs({old,original,new,s,r,a}) do
        assert(src.positive(row.clockInstance) and src.positive(row.clockEpoch) and
            row.clockInstance==b.ClockInstance and row.clockEpoch==b.ClockEpoch,"unrelated clock")
    end
    local function bits(n)
        assert(type(n)=="string" and #n==16 and n:match("^[0-7][A-F0-9]+$") and
            n:sub(1,3)~="7FF","invalid native instant")
        return n
    end
    -- Canonical nonnegative binary64 values sort exactly by these 16 digits.
    local deadline,retired,admitted=bits(s.deadlineBits),bits(r.bits),bits(a.bits)
    assert(deadline==c.DeadlineBits and retired==c.RetirementBits and admitted==c.AdmissionBits,
        "native instants differ from claim")
    assert(bits(original.bits)<=retired and not earlier(ret.elapsedNs,old.elapsedNs) and not earlier(new.elapsedNs,ret.elapsedNs),
        "original admission or retirement out of order")
    assert(retired<=admitted and admitted<deadline,"replacement outside exclusive native timeout")
    local last_receive
    if require_last_receive or s.lastReceiveBits~=nil then
        assert(s.lastReceiveBits~=nil,"missing native last receive")
        last_receive=bits(s.lastReceiveBits)
        assert(last_receive<=retired and last_receive<deadline,"native last receive out of order")
        local function seconds(raw)
            local high=tonumber(raw:sub(1,3),16)
            local fraction=tonumber(raw:sub(4),16)
            local significand=fraction/4503599627370496
            if high==0 then return significand*2^-1022 end
            return (1+significand)*2^(high-1023)
        end
        assert(seconds(last_receive)+ret.timeoutSeconds==seconds(deadline),
            "native last receive disagrees with expiry")
    end
    -- Retain the observed timer separately from the launcher's claim.
    return true,{ClockInstance=s.clockInstance,ClockEpoch=s.clockEpoch,TimeoutSeconds=ret.timeoutSeconds,
        OriginalRef=old.sequence,RetirementRef=ret.sequence,AdmissionRef=new.sequence,
        OriginalBits=original.bits,LastReceiveBits=last_receive,RetirementBits=retired,AdmissionBits=admitted,DeadlineBits=deadline}
end

local function sequence(value)
    return type(value)=="number" and value>0 and value<=9007199254740991 and value%1==0
end

-- This is a separate WS-216 observation on an otherwise valid concurrent
-- review. A late or absent event supplies no transport-completion credit.
function old_transport_closure(j,old,new,final,context)
    local header,records=j.header,context.records
    local host,original,replacement=records.Host,records.B,records.BClean
    assert(header.kind=="authorityCapture" and header.schemaVersion==1 and
        host.role=="Host" and header.process==host.identity and
        header.runId==context.session and header.sessionId==context.session,
        "wrong overlap Host stream")
    assert(j.admissions[old.epoch]==old and j.admissions[new.epoch]==new and
        old.player==new.player and old.peer~=new.peer and old.epoch~=new.epoch and
        original.role=="B" and original.attempt==1 and original.baselineEpoch==old.epoch and
        replacement.role=="BClean" and replacement.attempt==2 and replacement.baselineEpoch==new.epoch and
        original.identity~=replacement.identity and original.pid~=replacement.pid and original.capture~=replacement.capture,
        "wrong overlap original role or epoch")
    local phase=context.recipient
    assert(phase and phase.signal=="variant-replacement-final-recipient" and
        phase.role==replacement.role and phase.attempt==replacement.attempt and
        phase.process==replacement.identity and phase.epoch==new.epoch and phase.log==replacement.log and
        phase.tick==final.Tick and phase.line==final.RecipientLine and
        sequence(new.sequence) and sequence(final.Publication) and new.sequence<final.Publication,
        "invalid overlap final recipient boundary")
    local close
    for _,row in ipairs(j.rows) do
        if row.kind=="replacementTransportClosed" then
            assert(not close,"duplicate replaced link closure")
            assert(row.oldPeer==old.peer and row.oldEpoch==old.epoch and
                row.newPeer==new.peer and row.newEpoch==new.epoch and row.player==new.player,
                "foreign replaced link closure")
            assert(sequence(row.sequence) and new.sequence<row.sequence,
                "replaced link closure did not follow admission")
            close=row
        end
    end
    if not close then
        return {Status="unavailable",Reason="missing completed old link observation"}
    end
    if close.sequence>=final.Publication then
        return {Status="unavailable",Reason="closure not ordered before witnessed final publication",
            ClosureSequence=close.sequence}
    end
    -- The lifecycle reader already checks this barrier in the ordered original
    -- history, immediately before the clean original exit and after the final recipient.
    local alive,exit_order=context.beforeCleanup,context.exitOrder
    if original.stop~="Clean" or not alive or alive.State~="Running" then
        return {Status="unavailable",Reason="original process not observed alive before cleanup",
            ClosureSequence=close.sequence}
    end
    assert(alive.Kind=="Barrier" and alive.Signal=="original-stop-state" and alive.EvidenceId=="process-state" and
        alive.Role=="BOriginal" and alive.Attempt==original.attempt and alive.Process==original.identity and
        sequence(alive.Order) and sequence(exit_order) and alive.Order+1==exit_order,
        "wrong original before-cleanup witness")
    return {Status="observed",ClosureSequence=close.sequence,OriginalAdmission=old.sequence,
        ReplacementAdmission=new.sequence,BeforePublication=final.Publication,FinalRecipientLine=phase.line,
        OriginalProcess=original.identity,BeforeCleanupOrder=alive.Order}
end

function verify_publication_order(previousCommit,publication,currentCommit)
    assert(sequence(publication) and sequence(currentCommit) and publication<currentCommit and
        (previousCommit==nil or (sequence(previousCommit) and previousCommit<publication)),
        "state publication outside its adjacent lane commits")
    return true
end

local function matched(j,role,client,tick,src)
    local m=j.commits[tick]
    local p=j.published[identity.publication(role.peer,role.epoch,tick)]
    local r=client.snapshots[tick]
    assert(m and p and r and r.epoch==role.epoch and r.tick==tick and p.sequence>role.sequence,
        "missing rejoin source at "..tick)
    local previous=j.commits[tick-1]
    assert(tick==1 or previous,"missing previous lane commit at "..tick)
    verify_publication_order(previous and previous.sequence,p.sequence,m.sequence)
    local state=m.snapshot
    assert(src.positive(state.bodyId) and (state.owner==null or src.positive(state.owner)))
    for _,v in ipairs({state.revision,state.contacts}) do assert(v==0 or src.positive(v)) end
    assert(p.state,"missing rejoin publication state")
    for _,row in ipairs({p.state,r}) do
        assert(row.bodyId==state.bodyId and row.revision==state.revision and row.contacts==state.contacts and
            row.owner==state.owner and #row.positionMm==3 and #state.positionMm==3,"rejoin publication differs")
        for i=1,3 do assert(row.positionMm[i]==state.positionMm[i],"rejoin position differs") end
    end
    return state,{Tick=tick,Commit=m.sequence,Publication=p.sequence,RecipientLine=r.line}
end

local function offers(script,client,optional)
    local count=0
    for send,target,action in script:gmatch("(%d+) (%d+) (%a+)") do
        count=count+1
        local input=client.inputs[count]
        if input then
            assert(input.action==action and input.targetTick==tonumber(target) and
                input.confirmedTick>=tonumber(send) and input.confirmedTick<input.targetTick and
                client.snapshots[input.confirmedTick].line<input.line,"unexpected scripted input")
        else
            assert(optional==tonumber(target) and action=="left","missing scripted input")
        end
    end
    assert(count>0 and #client.inputs<=count,"extra rejoin input")
end

local function cue_origin(j,old,new,original,replacement,hold,finish,body,link,src)
    local cue=one(j.cues,function(r) return r.tick>=old.tick and r.tick<=finish end,"original cue")
    local pub=one(j.rows,function(r)
        return r.kind=="publishCue" and r.epoch==old.epoch and r.peer==old.peer and r.id==cue.id
    end,"original publication")
    local seen=one(original.cues,function(r) return r.deliveredThrough<=hold or r.id==cue.id end,"original delivery")
    local snap=original.snapshots[seen.deliveredThrough]
    assert(cue.tick==pub.tick and seen.tick==cue.tick and seen.id==cue.id and seen.deliveredThrough<=hold and
        snap.epoch==old.epoch and snap.line<seen.line and cue.sequence<pub.sequence and pub.sequence<=link.Publication)
    for _,r in ipairs(replacement.cues) do assert(r.deliveredThrough>finish and r.id~=cue.id,"replayed cue") end
    local reply=one(j.rows,function(r)
        if r.kind=="publishCue" and r.peer==new.peer and r.epoch==new.epoch then
            assert(r.tick>finish and r.id~=cue.id,"replayed publication")
        end
        return r.kind=="validatedWorkerReply" and r.contact and r.contact~=null and r.contact.cueId==cue.id
    end,"original contact acknowledgement")
    for _,k in ipairs({"bodyId","beginTick","cueId"}) do assert(src.positive(reply.contact[k]),"missing contact field") end
    for k in pairs(reply.contact) do
        assert(k=="bodyId" or k=="beginTick" or k=="cueId","unexpected contact field")
    end
    local begin=j.commits[reply.contact.beginTick]
    assert(src.positive(reply.requestId) and src.positive(reply.incarnation) and
        (reply.direction==0 or reply.direction==1 or reply.direction==-1) and reply.contactAck==true and
        reply.contact.bodyId==body and reply.tick==cue.tick and begin.tick>=old.tick and begin.tick<cue.tick and
        begin.began==true and begin.snapshot.bodyId==body and begin.sequence<reply.sequence and reply.sequence<cue.sequence,
        "contact did not follow physical begin and acknowledgement")
    return {Commit=cue.sequence,ContactCommit=begin.sequence,Acknowledgement=reply.sequence,
        Publication=pub.sequence,RecipientLine=seen.line}
end

local function qpc_separated(exit,commit,src)
    assert(src.positive(exit.exitObservedQpc) and src.positive(commit.preApplyQpc) and
        src.positive(exit.exitQpcHz) and src.positive(commit.preApplyQpcHz) and
        exit.exitQpcHz==commit.preApplyQpcHz,"missing or mismatched local Windows QPC observations")
    local earlier=identity.decimal(exit.exitObservedQpc)
    local later=identity.decimal(commit.preApplyQpc)
    -- Use decimal digits for an exact comparison even above Lua's safe range.
    -- Equal samples and immediate successors leave one quantum unresolved.
    local nextQuantum=earlier:gsub("(%d)(9*)$",function(digit,nines)
        return tostring(tonumber(digit)+1)..string.rep("0",#nines)
    end)
    assert(#earlier<#later or (#earlier==#later and earlier<later),"original exit did not precede Host pre-apply")
    assert(nextQuantum~=later,"original exit and Host pre-apply are one QPC quantum apart")
end

function verify_moving_order(exit,commit,effect,recipient,activation,baseline,src)
    assert(type(exit)=="table" and type(commit)=="table" and type(effect)=="table" and
        type(recipient)=="table" and type(activation)=="table" and type(baseline)=="table",
        "missing moving-owner chronology source")
    assert(commit.kind=="laneCommit" and sequence(commit.tick) and commit.tick==effect.tick and
        commit.tick==recipient.Tick and commit.sequence==effect.commitRef and commit.sequence==recipient.Commit,
        "A publication does not match the applied motion lane commit")
    assert(sequence(baseline.tick) and baseline.tick>=effect.tick,
        "replacement baseline predates actual A motion")
    qpc_separated(exit,commit,src)
    -- FixedUpdate publishes state before FixedPostUpdate records its lane
    -- commit and applied input. All three must precede fresh activation.
    verify_publication_order(nil,recipient.Publication,commit.sequence)
    assert(sequence(effect.sequence) and sequence(activation.sequence) and commit.sequence<effect.sequence and
        effect.sequence<activation.sequence and sequence(activation.tick) and
        effect.tick<=activation.tick and activation.tick<=baseline.tick,
        "A motion publication, commit and applied input did not precede fresh activation in recorded order")
    return true
end

-- Source custody and the original local Windows scope stay with the caller.
local function moving_sources(c,j,new,e,recipient,baseline,src,originals)
    assert(type(originals)=="table","missing independent moving-owner sources")
    local exit=assert(originals.OriginalExit,"missing original crash exit")
    local completion=assert(originals.WorkerCompletion,"missing original moving-owner worker completion")
    local binding=c.NativeExpiry.Binding
    assert(exit.Kind=="OriginalExited" and exit.HasExited==true and exit.Role=="B" and exit.Attempt==1 and
        exit.Process==binding.OldProcess and src.positive(exit.Pid) and src.pin(exit.EvidenceId),
        "original crash exit differs from the closed process observation")
    local commit=j.commits[e.tick]
    verify_moving_order(exit,commit,e,recipient,new,baseline,src)
    local exchange=one(j.rows,function(r) return r.kind=="worker" and r.tick==e.tick and r.requestId==e.requestId end,
        "moving-owner Host worker exchange")
    local reply=one(j.rows,function(r)
        return r.kind=="validatedWorkerReply" and r.tick==e.tick and r.requestId==e.requestId
    end,"moving-owner validated worker reply")
    assert(src.positive(exchange.incarnation) and src.positive(exchange.workerPid) and exchange.requestTick==e.tick and
        exchange.outcome=="reply" and exchange.returnedRequestId==e.requestId and
        exchange.returnedIncarnation==exchange.incarnation and reply.incarnation==exchange.incarnation and
        exchange.sequence<reply.sequence and reply.sequence<recipient.Publication and reply.direction==1,
        "moving-owner Host reply does not precede the applied movement")
    assert(src.pin(originals.WorkerSha256) and completion.kind=="worker_completion" and completion.schemaVersion==1 and
        src.positive(completion.sequence) and completion.pid==exchange.workerPid and
        completion.incarnation==exchange.incarnation and completion.requestId==identity.decimal(e.requestId) and
        completion.requestTick==exchange.requestTick and completion.outcome=="reply" and completion.direction==1 and
        completion.requestXmm==e.beforeXMm and
        type(reply.contactAck)=="boolean" and completion.contactAck==(reply.contactAck and 1 or 0),
        "independent worker reply differs from the actual moving-owner exchange")
    return {OriginalExitSha256=exit.EvidenceId,ExitObservedQpc=exit.exitObservedQpc,
        PreApplyQpc=commit.preApplyQpc,QpcHz=commit.preApplyQpcHz,WorkerSha256=originals.WorkerSha256,
        WorkerCompletion=completion.sequence,HostExchange=exchange.sequence,Validation=reply.sequence}
end

function verify_original_baseline(j,admission,client,held,body,src)
    local baseline=client.baseline
    assert(src.positive(admission.tick) and admission.tick<=baseline.tick and baseline.tick<held.Tick,
        "original B admitted after its first baseline or baseline at hold")
    local state,link=matched(j,admission,client,baseline.tick,src)
    assert(state.bodyId==body and link.Publication<held.Publication,
        "original B baseline differs from the held lane or follows its publication")
    return link
end

function verify_final_retirement(retired,finish,publication,src,role)
    assert(not retired or (src.positive(retired.tick) and retired.tick>=finish and
        sequence(retired.sequence) and retired.sequence>publication),
        (role or "replacement B").." retired before the final publication")
    return true
end

-- The client offers from its latest confirmed tick, which can skip ahead inside
-- the authored six-tick lead. The offer must cite a snapshot it already had.
function verify_send_window(input,target,client,label)
    local confirmed=input and input.confirmedTick
    local seen=confirmed and client.snapshots[confirmed]
    assert(confirmed and confirmed>=target-6 and confirmed<target and seen and seen.line<input.line,label)
    return true
end

local function moving_offers(anchor,scripts,original,client)
    assert(scripts.BOriginal==nil and #original.inputs==0,"original B is not passive")
    local lines={}
    local function expect(offset,action)
        local target=anchor+offset
        local input=client.byTarget[target]
        verify_send_window(input,target,client,"unexpected moving-owner offer at "..target)
        assert(input.action==action,"unexpected moving-owner offer at "..target)
        table.insert(lines,string.format("%.0f %.0f %s\n",target-6,target,action))
    end
    expect(30,"take")
    for offset=60,79 do expect(offset,"right") end
    expect(150,"right")
    expect(214,"release")
    assert(#client.inputs==#lines and scripts.A==table.concat(lines),"moving-owner A script differs from reviewed schedule")
end

local function moving_release(j,a,client,body,tick,x,src)
    local offer=client.byTarget[tick]
    local before,after=j.commits[tick-1],j.commits[tick]
    local collect=one(j.rows,function(r)
        return r.kind=="host_input_collected" and r.peer==a.peer and r.epoch==a.epoch and r.player==a.player and
            r.targetTick==tick and r.inputSequence==offer.sequence and r.action=="release" and src.positive(r.collectOrdinal) and
            src.positive(r.collectedTick) and r.collectedTick<=tick
    end,"original A release collection")
    local previous,current=before.snapshot,after.snapshot
    assert(collect.sequence<after.sequence and before.sequence<after.sequence and previous.bodyId==body and current.bodyId==body and
        previous.owner==a.player and current.owner==null and current.revision==previous.revision+1 and
        previous.contacts==1 and current.contacts==1 and previous.positionMm[1]==x and current.positionMm[1]==x and
        after.beforeXMm==x and after.afterXMm==x and after.requestId==null and after.committedDirection==null,
        "original release did not preserve the lane and remove A ownership")
    for _,r in ipairs(j.rows) do
        if r.kind=="host_input_collected" and r.targetTick==tick then
            assert(r==collect,"competing input at original A release")
        end
    end
    return {InputLine=offer.line,Collection=collect.sequence,CollectOrdinal=collect.collectOrdinal,
        BeforeCommit=before.sequence,Commit=after.sequence}
end

function verify_original_a_admission(proof,c,j,old,new,observerA,hold,src)
    local moving=proof=="crash-rejoin-moving-owner"
    local concurrent=proof=="concurrent-same-player"
    local concurrent_a=concurrent and c.Lifecycle.AProcess~=nil
    if concurrent then
        assert(concurrent_a==(observerA~=nil),"unbound concurrent original A")
        if concurrent_a then
            local process=c.Lifecycle.AProcess
            assert(src.positive(process) and process~=c.Lifecycle.OriginalProcess and
                process~=c.Lifecycle.ReplacementProcess and process~=c.HostProcess,
                "concurrent original A shares a role identity")
        end
    end
    local a
    if moving or proof=="crash-rejoin-inside-timeout" or concurrent_a then
        a=assert(j.admissions[observerA.baseline.epoch],"Missing original A admission")
        assert(a.player~=old.player and a.player~=new.player and a.peer~=old.peer and a.peer~=new.peer
            and src.positive(a.tick) and a.tick<=observerA.baseline.tick and observerA.baseline.tick<hold
            and (moving or #observerA.inputs==0),"Invalid original A")
    end
    for epoch in pairs(j.admissions) do
        assert(epoch==old.epoch or epoch==new.epoch or (a and epoch==a.epoch),"additional peer")
    end
    return a,concurrent_a,concurrent
end

function verify_original_a_continuity(j,a,observerA,c,old,new,ret,hold,finish,body,held,src)
    local initial,initialLink=matched(j,a,observerA,observerA.baseline.tick,src)
    local seen,seenLink=matched(j,a,observerA,hold,src)
    local finalA,finalLink=matched(j,a,observerA,finish,src)
    verify_final_retirement(j.retired[a.epoch],finish,finalLink.Publication,src,"original A")
    assert(initial.bodyId==body and initialLink.Publication<old.sequence and seen==held and seenLink.Publication<ret.sequence and
        finalA.bodyId==body and finalLink.Publication>new.sequence,"A did not span the original B hold and replacement")
    return {Process=c.Lifecycle.AProcess,Epoch=a.epoch,Peer=a.peer,Player=a.player,
        Admission=a.sequence,Baseline=initialLink,Hold=seenLink,Final=finalLink}
end

function verify(proof,c,j,original,replacement,scripts,frame,src,observerA,movingOriginals,require_last_receive,transport)
    local anchor=c.AnchorTick
    local hold,take,move,finish=anchor+94,anchor+220,anchor+240,anchor+254
    local moving=proof=="crash-rejoin-moving-owner"
    local absentMove,release=anchor+150,anchor+214
    local baseline=replacement.baseline
    local old,new=j.admissions[original.baseline.epoch],j.admissions[baseline.epoch]
    local ret=j.retired[old.epoch]
    local a,concurrent_a,concurrent=verify_original_a_admission(proof,c,j,old,new,observerA,hold,src)
    for _,r in ipairs({old,new,ret}) do
        for _,k in ipairs({"peer","epoch","player","tick","elapsedNs"}) do assert(src.positive(r[k])) end
    end
    assert(old.peer~=new.peer and old.player==new.player and old.epoch<new.epoch and ret.peer==old.peer and
        ret.player==old.player and ret.reason=="replacement" and old.sequence<ret.sequence and ret.sequence<new.sequence and
        old.tick<=original.baseline.tick and original.baseline.tick<hold and hold<=ret.tick and ret.tick<=new.tick and
        new.tick<=baseline.tick and baseline.tick<=anchor+210,"ambiguous or late replacement")
    local _,timer=verify_native(c.NativeExpiry,old,ret,new,src,require_last_receive)
    local b=c.NativeExpiry.Binding
    local h=c.HostReplacement
    assert(h.OriginalEpoch==old.epoch and h.OriginalPeer==old.peer and h.OriginalTick==old.tick and
        h.ReplacementEpoch==new.epoch and h.ReplacementPeer==new.peer and h.Player==old.player and
        h.ClockInstance==old.clockInstance and h.ClockEpoch==old.clockEpoch and h.Reason==ret.reason and
        h.RetirementSequence==ret.sequence and h.RetirementTick==ret.tick and h.RetiredAtNs==ret.elapsedNs and
        h.ActivationSequence==new.sequence and h.ActivationTick==new.tick and h.ActivatedAtNs==new.elapsedNs,
        "launcher replacement barrier differs from closed authority journal")
    for _,key in ipairs({"Schema","Domain","OriginalRef","RetirementRef","AdmissionRef","RetirementBits","AdmissionBits","DeadlineBits"}) do
        assert(h.Claim[key]==c.NativeExpiry.Claim[key],"replacement claim differs at "..key)
    end
    assert(frame.Process==b.NewProcess and frame.Epoch==new.epoch and frame.BaselineLine==baseline.line and
        frame.BaselineTick==baseline.tick and frame.Tick>=baseline.tick and frame.Tick<=anchor+210,
        "replacement frame cites another baseline or misses cutoff")
    local held,heldLink=matched(j,old,original,hold,src)
    local first,baseLink=matched(j,new,replacement,baseline.tick,src)
    local body=held.bodyId
    local openingLink=verify_original_baseline(j,old,original,heldLink,body,src)
    local holdOwner,baseOwner=old.player,null
    local holdGeneration,baseGeneration=old.epoch,null
    local baseX=100
    if moving then
        holdOwner,baseOwner=a.player,a.player
        holdGeneration,baseGeneration=a.epoch,a.epoch
        baseX=110
    end
    assert(heldLink.Publication<ret.sequence and held.owner==holdOwner and held.positionMm[1]==100 and
        held.contacts==1 and first.owner==baseOwner and first.bodyId==body and first.positionMm[1]==baseX and
        first.contacts==1,"wrong holding state or replacement baseline")
    local refs={NativeTimer=timer,Lifecycle={Presentation=frame,ObserverSha256=c.ObserverSha256,OriginalAdmission=old.sequence,
        Retirement=ret.sequence,ReplacementAdmission=new.sequence,Barrier=h.EvidenceId,
        ReplacementStartOrder=c.Lifecycle.ReplacementStartOrder,OriginalExitOrder=c.Lifecycle.OriginalExitOrder,
        ReplacementAttemptOrder=c.Lifecycle.ReplacementAttemptOrder},OriginalBaseline=openingLink,Hold=heldLink,Ticks={}}
    if a then
        refs.OriginalA=verify_original_a_continuity(j,a,observerA,c,old,new,ret,hold,finish,body,held,src)
    end
    if moving then
        moving_offers(anchor,scripts,original,observerA)
        for _,tick in ipairs({take,move}) do
            local offer=assert(replacement.byTarget[tick],"missing moving-owner replacement offer")
            verify_send_window(offer,tick,replacement,"wrong moving-owner replacement send lead")
        end
    else
        offers(scripts.BOriginal,original,concurrent and ret.tick<move-6 and move or nil)
    end
    offers(scripts.BReplacement,replacement)
    if concurrent then
        local offer=original.byTarget[move]
        local ids=json.mark_as_array({})
        for _,r in ipairs(j.rows) do
            if r.kind=="host_input_collected" and r.peer==old.peer and r.epoch==old.epoch and r.targetTick==move then
                assert(offer and r.inputSequence==offer.sequence and r.action==offer.action,"unattributed old collection")
                table.insert(ids,r.sequence)
            end
        end
        refs.OldConcurrentMotion={Status=offer and "observed-offer-no-applied-effect" or "retired-before-send-no-offer-observed",
            OfferLine=offer and offer.line or null,CollectionRefs=ids,RetirementRef=ret.sequence}
    end
    local function effect(tick,role,client,action,key)
        local e=one(j.effects,function(row) return row.tick==tick end,key or "applied input at "..tick)
        assert(e.action==action and e.bodyId==body)
        if action=="take" then assert(e.beforeOwner==null and e.afterOwner==role.player,"wrong take") end
        local link=src.effect(j,e,role,client)
        if key then refs[key]=link end
        return e,link
    end
    if moving then
        effect(anchor+30,a,observerA,"take","OriginalTake")
        local opening={}
        for offset=60,79 do
            local tick=anchor+offset
            local stride,link=effect(tick,a,observerA,"right")
            assert(stride.beforeXMm==-100+(offset-60)*10 and stride.afterXMm==stride.beforeXMm+10 and
                j.commits[tick].snapshot.owner==a.player,"wrong original A opening stride")
            table.insert(opening,link)
        end
        local stride=effect(absentMove,a,observerA,"right","AbsentMotion")
        local previous=j.commits[absentMove-1].snapshot
        local moved,movedLink=matched(j,a,observerA,absentMove,src)
        assert(previous.bodyId==body and previous.owner==a.player and previous.positionMm[1]==100 and previous.contacts==1 and
            stride.beforeXMm==100 and stride.afterXMm==110 and moved.bodyId==body and moved.owner==a.player and
            moved.positionMm[1]==110 and moved.contacts==1 and moved.revision>previous.revision and
            first.revision==moved.revision and first.positionMm[2]==moved.positionMm[2] and first.positionMm[3]==moved.positionMm[3],
            "wrong A-applied movement or stale replacement baseline")
        refs.MovingOwner=moving_sources(c,j,new,stride,movedLink,baseline,src,movingOriginals)
        refs.MovingOwner.Opening=opening
        refs.MovingOwner.ConfirmedMotion=movedLink
        refs.MovingOwner.Release=moving_release(j,a,observerA,body,release,baseX,src)
    else
        effect(anchor+30,old,original,"take","OriginalTake")
    end
    local acquisition=effect(take,new,replacement,"take","ReplacementTake")
    local motion=effect(move,new,replacement,"right","ReplacementMotion")
    for _,e in ipairs(j.effects) do
        if concurrent_a and e.tick<=finish then
            assert(e.peer~=a.peer and e.epoch~=a.epoch and e.player~=a.player,
                "passive concurrent original A applied an input")
        end
        if moving and e.tick<=finish then
            local opening=e.epoch==a.epoch and e.peer==a.peer and e.player==a.player and
                (e.tick==anchor+30 or (e.tick>=anchor+60 and e.tick<=anchor+79) or e.tick==absentMove)
            assert(opening or e==acquisition or e==motion,"unattributed or second moving-owner effect")
        elseif e.tick>=baseline.tick and e.tick<=finish then
            assert(e==acquisition or e==motion,"unattributed or second replacement effect")
        end
    end
    if moving then
        refs.Cue=cue_origin(j,a,new,observerA,replacement,hold,finish,body,refs.OriginalA.Hold,src)
    else
        refs.Cue=cue_origin(j,old,new,original,replacement,hold,finish,body,heldLink,src)
    end
    local ticks,prev,previousLink={}
    for tick=baseline.tick,finish do
        local state,link=matched(j,new,replacement,tick,src)
        local commit=j.commits[tick]
        local x=baseX+(tick>=move and 10 or 0)
        local stride=tick==move or (moving and tick==absentMove)
        local expectedOwner=tick>=take and new.player or null
        if moving and tick<release then expectedOwner=a.player end
        assert(state.owner==expectedOwner and state.bodyId==body and state.positionMm[1]==x and
            state.positionMm[2]==first.positionMm[2] and state.positionMm[3]==first.positionMm[3] and
            state.contacts==first.contacts and commit.afterXMm==x and commit.beforeXMm==x-(stride and 10 or 0) and
            replacement.snapshots[tick].baseline==(tick==baseline.tick),"unexpected replacement state at "..tick)
        if tick==take then assert(prev and prev.revision==acquisition.beforeRevision) end
        if prev then assert(state.revision>=prev.revision and link.Commit>previousLink.Commit and
            link.RecipientLine>previousLink.RecipientLine,"nonmonotonic replacement") end
        table.insert(ticks,tick)
        table.insert(refs.Ticks,link)
        prev,previousLink=state,link
    end
    verify_final_retirement(j.retired[new.epoch],finish,previousLink.Publication,src)
    if concurrent and transport then
        local closure=old_transport_closure(j,old,new,previousLink,transport)
        refs.OldTransportClosure=closure
        if concurrent_a then
            refs.OriginalA.AfterTransportClosure=closure.Status=="observed" and
                closure.ClosureSequence<refs.OriginalA.Final.Publication
        end
    end
    assert(prev.revision>first.revision,"missing revised replacement state")
    local final=replacement.snapshots[finish]
    return {Host={
        Original={Process=b.OldProcess,Peer=old.peer,Epoch=old.epoch,Generation=old.epoch,Player=old.player,
            HostProcess=b.Host,Body=body,OwnerGeneration=holdGeneration,Tick=hold,Xmm=held.positionMm[1],Hits=held.contacts,
            AdmissionSequence=old.sequence},
        Retirement={HostProcess=b.Host,Generation=old.epoch,Reason="replaced",Sequence=ret.sequence,ElapsedNs=ret.elapsedNs},
        Replacement={Process=b.NewProcess,Peer=new.peer,Epoch=new.epoch,Generation=new.epoch,Player=new.player,
            HostProcess=b.Host,Sequence=new.sequence,ElapsedNs=new.elapsedNs},
        Baseline={HostProcess=b.Host,Generation=new.epoch,Process=b.NewProcess,Body=body,Tick=baseLink.Tick,
            RecipientTick=baseline.tick,Xmm=first.positionMm[1],RecipientXmm=baseline.positionMm[1],Hits=first.contacts,
            RecipientHits=baseline.contacts,Revision=first.revision,RecipientRevision=baseline.revision,OwnerGeneration=baseGeneration,
            RecipientOwnerGeneration=baseGeneration,RecipientFirstBaseline=baseline.baseline,Sequence=baseLink.Publication,CueIds=json.mark_as_array({})}},
        Motion={HostProcess=b.Host,Body=body,RecipientProcess=b.NewProcess,RecipientTick=final.tick,RecipientGeneration=new.epoch,
            ObservedTicks=ticks,CueIds=json.mark_as_array({}),FinalXmm=prev.positionMm[1],RecipientXmm=final.positionMm[1],
            FinalHits=prev.contacts,RecipientHits=final.contacts,PeakControllingGenerations=1,FinalOwnerGeneration=new.epoch,
            RecipientOwnerGeneration=final.epoch,FinalRevision=prev.revision,RecipientRevision=final.revision,
            MotionEffects={{Generation=motion.epoch,Tick=motion.tick,DeltaXmm=motion.afterXMm-motion.beforeXMm,RequestId=motion.requestId}}},
        SourceRefs=refs}
end
