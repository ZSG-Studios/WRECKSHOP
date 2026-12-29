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

function verify_native(expiry,old,ret,new,src)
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
    -- Retain the observed timer separately from the launcher's claim.
    return true,{ClockInstance=s.clockInstance,ClockEpoch=s.clockEpoch,TimeoutSeconds=ret.timeoutSeconds,
        OriginalRef=old.sequence,RetirementRef=ret.sequence,AdmissionRef=new.sequence,
        OriginalBits=original.bits,RetirementBits=retired,AdmissionBits=admitted,DeadlineBits=deadline}
end

local function matched(j,role,client,tick,src)
    local m=j.commits[tick]
    local p=j.published[identity.publication(role.peer,role.epoch,tick)]
    local r=client.snapshots[tick]
    assert(m and p and r and r.epoch==role.epoch and r.tick==tick and p.sequence>role.sequence,
        "missing rejoin source at "..tick)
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

function verify(proof,c,j,original,replacement,scripts,frame,src)
    local anchor=c.AnchorTick
    local hold,take,move,finish=anchor+94,anchor+220,anchor+240,anchor+254
    local baseline=replacement.baseline
    local old,new=j.admissions[original.baseline.epoch],j.admissions[baseline.epoch]
    local ret=j.retired[old.epoch]
    for epoch in pairs(j.admissions) do assert(epoch==old.epoch or epoch==new.epoch,"additional peer") end
    for _,r in ipairs({old,new,ret}) do
        for _,k in ipairs({"peer","epoch","player","tick","elapsedNs"}) do assert(src.positive(r[k])) end
    end
    assert(old.peer~=new.peer and old.player==new.player and old.epoch<new.epoch and ret.peer==old.peer and
        ret.player==old.player and ret.reason=="replacement" and old.sequence<ret.sequence and ret.sequence<new.sequence and
        old.tick<=hold and hold<=ret.tick and ret.tick<=new.tick and
        new.tick<=baseline.tick and baseline.tick<=anchor+210,"ambiguous or late replacement")
    local _,timer=verify_native(c.NativeExpiry,old,ret,new,src)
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
    assert(heldLink.Publication<ret.sequence and held.owner==old.player and held.positionMm[1]==100 and
        held.contacts==1 and first.owner==null and first.bodyId==body and first.positionMm[1]==100 and
        first.contacts==1,"wrong holding state or replacement baseline")
    local refs={NativeTimer=timer,Lifecycle={Presentation=frame,ObserverSha256=c.ObserverSha256,OriginalAdmission=old.sequence,
        Retirement=ret.sequence,ReplacementAdmission=new.sequence,Barrier=h.EvidenceId,
        ReplacementStartOrder=c.Lifecycle.ReplacementStartOrder,OriginalExitOrder=c.Lifecycle.OriginalExitOrder,
        ReplacementAttemptOrder=c.Lifecycle.ReplacementAttemptOrder},Hold=heldLink,Ticks={}}
    local concurrent=proof=="concurrent-same-player"
    offers(scripts.BOriginal,original,concurrent and ret.tick<move-6 and move or nil)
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
        local e=one(j.effects,function(row) return row.tick==tick end,key)
        assert(e.action==action and e.bodyId==body)
        if action=="take" then assert(e.beforeOwner==null and e.afterOwner==role.player,"wrong take") end
        refs[key]=src.effect(j,e,role,client)
        return e
    end
    effect(anchor+30,old,original,"take","OriginalTake")
    local acquisition=effect(take,new,replacement,"take","ReplacementTake")
    local motion=effect(move,new,replacement,"right","ReplacementMotion")
    for _,e in ipairs(j.effects) do
        if e.tick>=baseline.tick and e.tick<=finish then
            assert(e==acquisition or e==motion,"unattributed or second replacement effect")
        end
    end
    refs.Cue=cue_origin(j,old,new,original,replacement,hold,finish,body,heldLink,src)
    local ticks,prev,previousLink={}
    for tick=baseline.tick,finish do
        local state,link=matched(j,new,replacement,tick,src)
        local commit=j.commits[tick]
        local x=tick>=move and 110 or 100
        assert(state.owner==(tick>=take and new.player or null) and state.bodyId==body and state.positionMm[1]==x and
            state.positionMm[2]==first.positionMm[2] and state.positionMm[3]==first.positionMm[3] and
            state.contacts==first.contacts and commit.afterXMm==x and commit.beforeXMm==x-(tick==move and 10 or 0) and
            replacement.snapshots[tick].baseline==(tick==baseline.tick),"unexpected replacement state at "..tick)
        if tick==take then assert(prev and prev.revision==acquisition.beforeRevision) end
        if prev then assert(state.revision>=prev.revision and link.Commit>previousLink.Commit and
            link.RecipientLine>previousLink.RecipientLine,"nonmonotonic replacement") end
        table.insert(ticks,tick)
        table.insert(refs.Ticks,link)
        prev,previousLink=state,link
    end
    assert(prev.revision>first.revision,"missing revised replacement state")
    local final=replacement.snapshots[finish]
    return {Host={
        Original={Process=b.OldProcess,Peer=old.peer,Epoch=old.epoch,Generation=old.epoch,Player=old.player,
            HostProcess=b.Host,Body=body,OwnerGeneration=old.epoch,Tick=hold,Xmm=held.positionMm[1],Hits=held.contacts,
            AdmissionSequence=old.sequence},
        Retirement={HostProcess=b.Host,Generation=old.epoch,Reason="replaced",Sequence=ret.sequence,ElapsedNs=ret.elapsedNs},
        Replacement={Process=b.NewProcess,Peer=new.peer,Epoch=new.epoch,Generation=new.epoch,Player=new.player,
            HostProcess=b.Host,Sequence=new.sequence,ElapsedNs=new.elapsedNs},
        Baseline={HostProcess=b.Host,Generation=new.epoch,Process=b.NewProcess,Body=body,Tick=baseLink.Tick,
            RecipientTick=baseline.tick,Xmm=first.positionMm[1],RecipientXmm=baseline.positionMm[1],Hits=first.contacts,
            RecipientHits=baseline.contacts,Revision=first.revision,RecipientRevision=baseline.revision,OwnerGeneration=null,
            RecipientOwnerGeneration=null,RecipientFirstBaseline=baseline.baseline,Sequence=baseLink.Publication,CueIds=json.mark_as_array({})}},
        Motion={HostProcess=b.Host,Body=body,RecipientProcess=b.NewProcess,RecipientTick=final.tick,RecipientGeneration=new.epoch,
            ObservedTicks=ticks,CueIds=json.mark_as_array({}),FinalXmm=prev.positionMm[1],RecipientXmm=final.positionMm[1],
            FinalHits=prev.contacts,RecipientHits=final.contacts,PeakControllingGenerations=1,FinalOwnerGeneration=new.epoch,
            RecipientOwnerGeneration=final.epoch,FinalRevision=prev.revision,RecipientRevision=final.revision,
            MotionEffects={{Generation=motion.epoch,Tick=motion.tick,DeltaXmm=motion.afterXMm-motion.beforeXMm,RequestId=motion.requestId}}},
        SourceRefs=refs}
end
