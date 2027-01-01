-- Original same-Host facts for the distinct moving-owner plate. No lifecycle
-- timestamp conversion or inferred exit-before-move relation is performed here.
local null=import("core.base.json",{anonymous=true}).purenull
local function exists(v) return v~=nil and v~=null end
local function one(rows,test,label)
    local found
    for _,row in pairs(rows) do if test(row) then assert(not found,"ambiguous "..label);found=row end end
    return assert(found,"missing "..label)
end
-- The confirmed tick can skip ahead inside the authored six-tick lead, but the
-- offer must cite a snapshot this client had already logged.
function offer(record,rows,sequence,target,action)
    local found,line= nil,0
    for raw in io.readfile(record.stdout,{encoding="binary"}):gmatch("([^\n]*)\n") do
        line=line+1;raw=raw:gsub("\r$","")
        local ep,seq,cited,t,act=raw:match("^client_input local_us=%d+ epoch=(%d+) sequence=(%d+) confirmed_tick=(%d+) target_tick=(%d+) action=(%a+)$")
        if ep==record.baselineEpoch and seq==sequence then
            local confirmed=tonumber(cited)
            assert(not found and tonumber(t)==target and confirmed>=target-6 and confirmed<target and act==action,
                "moving-owner actual offer differs or duplicated")
            local seen=one(rows,function(r) return r.tick==confirmed end,"moving-owner offered snapshot")
            assert(seen.line<line,"moving-owner offer precedes its confirmed snapshot")
            found={Ref=record.stdout..":"..line,Raw=raw}
        end
    end
    return assert(found,"moving-owner original offer absent")
end
function facts(plan,records,phases,obs,native)
    assert(plan.Variant=="crash-rejoin-moving-owner","unselected moving-owner source")
    local host,a,old,new=assert(records.Host),assert(records.A),assert(records.B),assert(records.BClean)
    assert(host.authority_header and host.authority_end and a.run==host.run and old.run==host.run and new.run==host.run and
        a.session==host.session and old.session==host.session and new.session==host.session and
        a.attempt==1 and old.attempt==1 and new.attempt==2 and a.identity~=old.identity and a.identity~=new.identity and
        old.identity~=new.identity and a.identity~=host.identity and old.identity~=host.identity and new.identity~=host.identity,
        "moving-owner original capture association differs")
    assert(old.stop_mode=="Crash" and old.stop and old.stop.verdict=="crash-exit" and
        a.stop_mode=="Clean" and new.stop_mode=="Clean","moving-owner actual terminals absent")
    local ar,br,nr=assert(obs.client_rows(a,true)),assert(obs.client_rows(old,false)),assert(obs.client_rows(new,true))
    assert(a.capture_header and a.capture_end and new.capture_header and new.capture_end and old.capture_header,
        "moving-owner original capture unavailable")
    local aa=assert(obs.admissions[a.baselineEpoch]);local ba=assert(obs.admissions[old.baselineEpoch])
    local na=assert(obs.admissions[new.baselineEpoch]);local ap,bp=obs.decimal(aa.player),obs.decimal(ba.player)
    assert(ap~=bp and bp==obs.decimal(na.player) and a.baselineEpoch~=old.baselineEpoch and
        a.baselineEpoch~=new.baselineEpoch and old.baselineEpoch~=new.baselineEpoch and
        obs.decimal(aa.peer)~=obs.decimal(ba.peer) and obs.decimal(aa.peer)~=obs.decimal(na.peer) and
        aa.sequence<ba.sequence and ba.sequence<na.sequence and native.original==ba and native.admitted==na,
        "moving-owner admitted identity or native replacement differs")
    local function sample(rows,record,offset,x,owner)
        local row=one(rows,function(r) return r.tick==plan.AnchorTick+offset end,"original moving-owner recipient")
        local commit=assert(obs.commits[row.tick]);local s=assert(commit.snapshot)
        assert(row.process==record.identity and row.epoch==record.baselineEpoch and row.positionMm[1]==x and row.owner==owner and
            row.bodyId==obs.decimal(s.bodyId) and row.owner==(exists(s.owner) and obs.decimal(s.owner) or nil) and
            row.revision==obs.decimal(s.revision) and row.contacts==s.contacts and #row.positionMm==3 and #s.positionMm==3 and
            obs.journal[commit.sequence]==commit,"moving-owner Host/recipient differs")
        for i=1,3 do assert(row.positionMm[i]==s.positionMm[i],"moving-owner recipient position differs") end
        return row
    end
    local heldA=sample(ar,a,94,100,ap);local heldB=sample(br,old,94,100,ap)
    assert(heldA.bodyId==heldB.bodyId and heldA.contacts==1 and heldB.contacts==1,"moving-owner original held body differs")
    local before=one(nr,function(r) return r.baseline end,"fresh first baseline")
    assert(before.tick<=plan.AnchorTick+210 and before.tick>=na.tick and before.positionMm[1]==110 and before.owner==ap and
        before.bodyId==heldA.bodyId and before.contacts==1 and before.epoch==new.baselineEpoch,"fresh baseline is pre-move or wrong recipient")
    local base=assert(obs.commits[before.tick]).snapshot
    assert(before.revision==obs.decimal(base.revision) and before.contacts==base.contacts and #base.positionMm==3,
        "fresh baseline Host revision/contact differs")
    for i=1,3 do assert(before.positionMm[i]==base.positionMm[i],"fresh baseline Host position differs") end
    local endA=sample(ar,a,254,120,bp);local endB=sample(nr,new,254,120,bp)
    assert(endA.bodyId==heldA.bodyId and endB.bodyId==heldA.bodyId and endA.contacts==1 and endB.contacts==1,"moving-owner final body/contact changed")
    for _,link in ipairs(obs.links) do assert(obs.decimal(link.epoch)~=old.baselineEpoch,"original B must remain passive") end
    local witnesses={}
    local function input(record,admission,offset,action)
        local target=plan.AnchorTick+offset
        local link=one(obs.links,function(r) return r.targetTick==target and obs.decimal(r.epoch)==record.baselineEpoch end,
            "moving-owner exact applied input")
        local collect=assert(obs.journal[link.collectedRef]);local commit=assert(obs.commits[target])
        assert(collect.kind=="host_input_collected" and obs.decimal(link.peer)==obs.decimal(admission.peer) and
            obs.decimal(link.player)==obs.decimal(admission.player) and link.action==action and link.tick==target and
            obs.decimal(collect.peer)==obs.decimal(link.peer) and obs.decimal(collect.epoch)==record.baselineEpoch and
            obs.decimal(collect.player)==obs.decimal(link.player) and collect.targetTick==target and collect.action==action and
            obs.decimal(collect.inputSequence)==obs.decimal(link.inputSequence) and
            obs.decimal(collect.collectOrdinal)==obs.decimal(link.collectOrdinal) and collect.sequence<link.sequence and
            link.commitRef==commit.sequence and obs.journal[commit.sequence]==commit,
            "moving-owner offer/collect/commit key differs")
        local original=offer(record,record==a and ar or nr,obs.decimal(link.inputSequence),target,action)
        local witness={Offer=original,Collected=collect.originalRef,Applied=link.originalRef,Commit=commit.originalRef}
        if action=="right" then
            assert(exists(commit.requestId) and exists(link.requestId) and
                obs.decimal(link.requestId)==obs.decimal(commit.requestId) and commit.committedDirection==1,
                "moving-owner request/commit differs")
            local reply=one(obs.journal,function(r) return r.kind=="validatedWorkerReply" and r.tick==target and
                exists(r.requestId) and obs.decimal(r.requestId)==obs.decimal(commit.requestId) end,"validated moving-owner reply")
            assert(reply.direction==1 and reply.sequence<commit.sequence,"moving-owner genuine reply order differs")
            witness.ValidatedReply=reply.originalRef
        end
        witnesses[#witnesses+1]=witness
        return commit
    end
    input(a,aa,30,"take")
    for tick=60,79 do input(a,aa,tick,"right") end
    local move=input(a,aa,150,"right")
    local movedA=sample(ar,a,150,110,ap)
    assert(move.beforeXMm==100 and move.afterXMm==110 and move.sequence<na.sequence and
        move.snapshot.positionMm[1]==110 and obs.decimal(move.snapshot.owner)==ap,
        "A movement did not precede fresh activation")
    input(a,aa,214,"release");input(new,na,220,"take")
    local last=input(new,na,240,"right");assert(last.beforeXMm==110 and last.afterXMm==120,"replacement movement differs")
    for _,r in ipairs(nr) do assert(r.epoch==new.baselineEpoch,"fresh recipient epoch changed") end
    for raw in io.readfile(new.stdout,{encoding="binary"}):gmatch("([^\n]*)\n") do
        assert(not raw:match("^client_cue "),"fresh recipient replayed historical contact cue")
    end
    local acknowledgements=0
    for _,row in pairs(obs.journal) do
        if row.kind=="validatedWorkerReply" and row.contactAck==true and row.tick>=plan.AnchorTick+60 and row.tick<=plan.AnchorTick+79 then
            assert(exists(row.contact) and obs.decimal(row.contact.bodyId)==heldA.bodyId,
                "original A acknowledged contact body differs")
            acknowledgements=acknowledgements+1
        end
    end
    assert(acknowledgements==1,"original A contact acknowledgement missing or duplicated")
    local cues=0
    for raw in io.readfile(a.stdout,{encoding="binary"}):gmatch("([^\n]*)\n") do
        if raw:match("^client_cue ") then cues=cues+1 end
    end
    assert(cues==1,"original A cue recipient missing or duplicated")
    for offset=94,254 do
        local commit=assert(obs.commits[plan.AnchorTick+offset]);local snapshot=assert(commit.snapshot)
        local x=offset<150 and 100 or offset<240 and 110 or 120
        local owner
        if offset<214 then owner=ap elseif offset>=220 then owner=bp end
        assert(snapshot.positionMm[1]==x and obs.decimal(snapshot.bodyId)==heldA.bodyId and
            (exists(snapshot.owner) and obs.decimal(snapshot.owner) or nil)==owner,
            "moving-owner canonical trajectory or ownership differs")
        if offset~=150 and offset~=240 then
            assert(commit.beforeXMm==commit.afterXMm,"moving-owner extra displacement")
        end
    end
    return {Status="original-moving-owner-facts-only",OriginalA={Process=a.identity,Player=ap,Epoch=a.baselineEpoch},
        HeldA=heldA.originalRef,HeldB=heldB.originalRef,MoveCommit=move.originalRef,Activation=na.originalRef,
        FirstBaseline=before.originalRef,FinalA=endA.originalRef,FinalB=endB.originalRef,Inputs=witnesses,
        MoveRecipient=movedA.originalRef}
end

-- MAIN's original local Windows QPC producers: never convert FILETIME or infer
-- an ordering from log arrival. All integer comparisons remain lossless.
function verify(plan,records,phases,obs,native)
    local result=facts(plan,records,phases,obs,native)
    local old,host=assert(records.B),assert(records.Host)
    local pin=assert(old.movingExit,"original pinned QPC exit unavailable")
    assert(not os.islink(pin.Path) and hash.sha256(pin.Path):upper()==pin.Sha256,
        "original QPC exit changed")
    local exit=obs.data.read(pin.Path)
    assert(exit.schema==1 and exit.pid==old.pid and exit.capture==old.native_capture and
        exit.code==0x57534352 and old.run==host.run and old.session==host.session,
        "original QPC exit scope differs")
    local function positive(value)
        local n=obs.decimal(value)
        assert(n~="0","positive native QPC integer unavailable")
        return n
    end
    local end_qpc,hz=positive(exit.exitObservedQpc),positive(exit.exitQpcHz)
    local commit=assert(obs.commits[plan.AnchorTick+150])
    local start_qpc,host_hz=positive(commit.preApplyQpc),positive(commit.preApplyQpcHz)
    assert(hz==host_hz,"original supervisor and Host QPC frequencies differ")
    local function successor(n)
        local out,carry={},true
        for i=#n,1,-1 do
            local digit=tonumber(n:sub(i,i))
            if carry then digit=digit+1;carry=digit==10;if carry then digit=0 end end
            table.insert(out,1,tostring(digit))
        end
        if carry then table.insert(out,1,"1") end
        return table.concat(out)
    end
    local uncertain=successor(end_qpc)
    assert(#start_qpc>#uncertain or #start_qpc==#uncertain and start_qpc>uncertain,
        "original exit-before-preapply is missing, reversed or within one QPC quantum")
    assert(hash.sha256(pin.Path):upper()==pin.Sha256,"original QPC exit changed during comparison")
    result.Status="original-moving-owner-sources-retained"
    result.ExitBeforeMove={Exit=pin,ExitObservedQpc=end_qpc,PreApplyQpc=start_qpc,QpcHz=hz,
        HostCommitRef=commit.originalRef,HostSequence=commit.sequence,HostProcess=host.identity}
    records.A.moving_witness=result
    return result
end