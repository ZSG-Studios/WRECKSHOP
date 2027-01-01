local opt={rootdir=os.scriptdir(),anonymous=true}
local pcall=import("lib.lua.pcall",{anonymous=true})
local src=import("sources",opt)
local review=import("review",opt)
local motion=import("review_motion",opt)

local function refuses(reason,check)
    local ok,err=pcall(check)
    assert(not ok and tostring(err):find(reason,1,true),tostring(err))
end

local function observation_custody()
    local data=import("data",{rootdir=path.join(os.scriptdir(),"../../../core"),anonymous=true})
    local current='{"Tick":174}'
    local reader={}
    function reader.read(file,pin,header,limit)
        assert(file=="independent-observations.json" and pin==nil and header==false and limit==8388608)
        return current,src.digest(current)
    end
    local function publish(change)
        local verified,pin=review.read_observation("independent-observations.json",reader,{
            decode=function(raw,label)
                if change then current='{"Tick":175}' end
                return data.decode(raw,label)
            end
        })
        assert(verified.Tick==174)
        -- Mirror the final route check against the current bytes.
        assert(src.digest(current)==pin,"rejoin observations changed before publication")
    end
    local function ticks()
        local list=data.array()
        for i=1,4 do
            list[i]={Tick=200+i,Commit=10*i+2,Publication=10*i+1,RecipientLine=i}
        end
        return list
    end
    local expected,retained=ticks(),ticks()
    review.verify_tick_references(expected,retained,data)
    retained[2].Publication=retained[2].Publication+1
    refuses("replacement publication differs on reread at tick 202",function()
        review.verify_tick_references(expected,retained,data)
    end)
    retained=ticks()
    retained[2],retained[3]=retained[3],retained[2]
    refuses("replacement publication differs on reread at tick 202",function()
        review.verify_tick_references(expected,retained,data)
    end)
    publish(false)
    refuses("rejoin observations changed before publication",function() publish(true) end)
end

local function originally_listed_concurrent()
    local dir=os.scriptdir()
    local data=import("data",{rootdir=path.join(dir,"../../../core"),anonymous=true})
    local materializer=import("materialize",{rootdir=path.join(dir,"../plan"),anonymous=true})
    local file=path.join(dir,"rejoin-plans.json")
    local registry=data.read(file)
    local current=hash.sha256(file):upper()
    local proof,anchor="concurrent-same-player",1526
    local listed="ACFE0B091662E65BE485558BBA52D329B39E931FA899971AAAD5F11F7CA28F12"
    local wrong="80CAC0403850E5B07AFAC1FC0B87E760ABDF27C3018471B9F40913475617AF79"
    local function selection(pin,comparer)
        local selected=review.verify_registry(proof,pin,current,registry.LegacySources,comparer)
        return review.comparison_plan(proof,registry,selected),selected
    end
    local selected,current_route=selection(current,current)
    assert(current_route and #selected.steps==14 and selected.steps[3].Role=="A"
        and selected.steps[4].By==93 and selected.steps[13].Role=="A")
    local historical,historical_current=selection(listed,current)
    assert(not historical_current and #historical.steps==11)
    refuses("unreviewed variant registry",function() selection(wrong,current) end)
    refuses("unreviewed variant registry",function() selection(listed,wrong) end)

    -- Both terminal NET57/64 originals retained these digests at anchor 1526.
    local canonical={
        BOriginal="09C55814F7E20A2F91803181F12DE2FB18A596E6F952A5FA0A9F5EAE196EE713",
        BReplacement="67C03EE6A0BAF1A049B91613B6D159B64DBB44E26C2B1C9E9E3B80434BE52AFD",
    }
    local function verify_canonical(role,text)
        assert(src.digest(text)==canonical[role],"historical canonical script differs for "..role)
    end
    local raw={
        BOriginalScript=materializer.script(selected.scripts.BOriginal,anchor),
        BReplacementScript=materializer.script(selected.scripts.BReplacement,anchor),
    }
    for _,role in ipairs({"BOriginal","BReplacement"}) do
        local text=raw[role.."Script"]
        verify_canonical(role,text)
        local from,to="left","right"
        if role=="BReplacement" then from,to="right","left" end
        local drift,count=text:gsub("1760 1766 "..from.."\n$","1760 1766 "..to.."\n")
        assert(count==1,"missing original +240 operand for "..role)
        refuses("historical canonical script differs for "..role,function() verify_canonical(role,drift) end)
    end
    local plan={ProofId=proof,AnchorTick=anchor,TimeoutSeconds=10,Steps={
        {Action="Start",Role="Host"},
        {Action="Wait",Role="Host",Signal="host-ready",Kind="HostReady"},
        {Action="Start",Role="BOriginal",Player="B",Attempt=1,ScriptSha256=canonical.BOriginal},
        {Action="Wait",Role="BOriginal",Signal="original-holds-after-entry",Kind="ConfirmedTick",Tick=1620},
        {Action="Start",Role="BReplacement",Player="B",Attempt=2,After="observed-original-still-live",
            ScriptSha256=canonical.BReplacement},
        {Action="Wait",Role="Host",Signal="overlap-retired-old-generation",Kind="ConcurrentReplacement",ByTick=1736},
        {Action="Wait",Role="BReplacement",Signal="replacement-first-baseline",Kind="FirstBaseline",ByTick=1736},
        {Action="Wait",Role="Host",Signal="single-generation-effect",Kind="ConfirmedTick",Tick=1780},
        {Action="Stop",Role="BOriginal",Mode="CleanIfRunning"},
        {Action="Stop",Role="BReplacement",Mode="Clean"},
        {Action="Stop",Role="Host",Mode="Clean"},
    }}
    local scripts=review.verify_plan_inputs(proof,anchor,plan,historical,materializer,raw,src,false)
    assert(scripts.A==nil and scripts.BOriginal==raw.BOriginalScript and scripts.BReplacement==raw.BReplacementScript)
end

local function registry()
    observation_custody()
    originally_listed_concurrent()
    local proof="crash-rejoin-inside-timeout"
    local current,old=string.rep("A",64),string.rep("B",64)
    local allow={[old]=true}
    assert(review.verify_launcher_command(review.verify_registry(proof,current,current,allow),"live-session"))
    refuses("incomplete portable rejoin release",function()
        review.verify_launcher_command(review.verify_registry(proof,current,current,allow))
    end)
    assert(not review.verify_launcher_command(review.verify_registry(proof,old,current,allow,current)))
    refuses("unreviewed variant registry",function() review.verify_registry(proof,old,current,allow) end)
    refuses("unreviewed variant registry",function() review.verify_registry(proof,old,current,{},current) end)
    refuses("unreviewed variant registry",function()
        review.verify_registry("crash-rejoin-moving-owner",old,current,allow,current)
    end)
    refuses("incomplete portable rejoin release",function() review.verify_launcher_command(false,"anything-else") end)
end

local function baseline()
    local json=import("core.base.json",{anonymous=true})
    local state={bodyId=9,owner=json.purenull,revision=0,contacts=0,positionMm={1,2,3}}
    local admit={peer=3,epoch=4,tick=7,sequence=12}
    local row={bodyId=9,owner=json.purenull,revision=0,contacts=0,positionMm={1,2,3},epoch=4,tick=8,line=6}
    local client={baseline=row,snapshots={[8]=row}}
    local publication={sequence=14,state=state}
    local j={commits={[7]={sequence=13},[8]={sequence=15,snapshot=state}},
        published={["3/4/8"]=publication}}
    local hold={Tick=9,Publication=16}
    local function check()
        return motion.verify_original_baseline(j,admit,client,hold,9,src)
    end
    assert(check().RecipientLine==6)
    admit.tick=9
    refuses("original B admitted after its first baseline",check)
    admit.tick=7
    publication.sequence=13
    refuses("state publication outside its adjacent lane commits",check)
    publication.sequence=14
    j.published["3/4/8"]=nil
    refuses("missing rejoin source at 8",check)
end

local function retirement()
    assert(motion.verify_final_retirement(nil,254,42,src))
    assert(motion.verify_final_retirement({tick=254,sequence=43},254,42,src))
    refuses("replacement B retired before the final publication",function()
        motion.verify_final_retirement({tick=254,sequence=42},254,42,src)
    end)
    refuses("replacement B retired before the final publication",function()
        motion.verify_final_retirement({tick=253,sequence=43},254,42,src)
    end)
end

local function killed_b_capture_partial_tail()
    local data=import("data",{rootdir=path.join(os.scriptdir(),"../../../core"),anonymous=true})
    local code,capture,request,terminal=0x57534352,string.rep("a",32),string.rep("b",32),string.rep("A",64)
    local original={role="B",pid=9,capture=capture,attempt=1,stop="Crash",exit=code,code=code,
        closed=true,cleanup_failed=false,substep="complete",baselineEpoch=1,crash_request=request,
        terminal_sha256=terminal,stopDiagnostics={verdict="crash-exit",code=code,epoch=1,capture=capture,
        terminalSha256=terminal,crash={schema=1,event="crash",role="B",attempt=1,pid=9,
            capture=capture,code=code,request=request}}}
    local header='{"kind":"capture","schemaVersion":1,"role":"client","runId":7,"sessionId":7,"process":9}\n'
    local frame='{"kind":"frame","sequence":1,"frame":1}\n'
    local complete=header..frame
    local partial='{"kind":"frame","sequence":2,"elapsedNs":10,"fr'
    local with_tail=complete..partial

    -- Exercise the exact collection and closed reread entry points, with an
    -- unchanged full original pin. The live helper must use the selected trace.
    local collector=import("rejoin_collection",opt)
    original.trace="client-b.trace.jsonl"
    local next_frame='{"kind":"frame","sequence":2,"elapsedNs":10,"h11Qpc":9223372036854775807,"frame":2'..
        ',"epoch":1,"confirmedTick":2,"appIntervalNs":{"value":10},"cpuTimeNs":{"value":3}'..
        ',"inputSampleNs":{"unavailable":"notSampled"},"renderExtent":{"value":[1280,720]}'..
        ',"outputExtent":{"value":[1280,720]},"qualityProfile":{"value":1}'..
        ',"presentIntervalNs":{"unavailable":"notSampled"},"gpuTimeNs":{"unavailable":"unsupported"}'..
        ',"displayMillihz":{"value":60000},"inputToVisibleNs":{"unavailable":"notSampled"}}'
    local function collected(raw,proof,role)
        local original_pin=src.digest(raw)
        return collector.read_client_capture(function(name)
            assert(name==original.trace and src.digest(raw)==original_pin,"different pinned original capture")
            return raw
        end,data,proof,role,original)
    end
    local function reread(raw,proof,portable)
        return review.read_original_b_capture(raw,src,data,proof,original,portable)
    end
    for _,proof in ipairs({"crash-rejoin-inside-timeout","crash-rejoin-moving-owner"}) do
        for _,route in ipairs({
            function(raw) return collected(raw,proof,"B") end,
            function(raw) return reread(raw,proof,true) end,
        }) do
            local intact=complete..next_frame.."\n"
            local complete_rows,complete_view=route(intact)
            assert(#complete_rows==3 and complete_rows[3].sequence==2 and complete_view==intact)
            for bytes=1,#next_frame-1 do
                local raw=complete..next_frame:sub(1,bytes)
                local prefix_rows,view=route(raw)
                assert(#prefix_rows==2 and view==complete and src.digest(view)~=src.digest(raw))
            end
            refuses("invalid original B capture tail",function() route(complete..next_frame) end)
            local link_head='{"kind":"link","sequence":2,"elapsedNs":10,'
            local confirmed='"phase":"clientConfirmed","epoch":1,"inputSequence":null,"requestId":null,"tick":2,"frame":1}'
            local input='"phase":"input","epoch":1,"inputSequence":1,"requestId":null,"tick":2,"frame":1}'
            for _,body in ipairs({confirmed,input,'"h11Qpc":42,'..confirmed}) do
                local link=link_head..body
                for bytes=1,#link-1 do
                    local raw=complete..link:sub(1,bytes)
                    local prefix_rows,view=route(raw)
                    assert(#prefix_rows==2 and view==complete and src.digest(view)~=src.digest(raw))
                end
                local intact_link=complete..link.."\n"
                local link_rows,link_view=route(intact_link)
                assert(#link_rows==3 and link_rows[3].sequence==2 and
                    link_rows[3].kind=="link" and link_rows[3].frame==1 and link_view==intact_link)
                refuses("invalid original B capture tail",function() route(complete..link) end)
                local wrong=link:gsub('"phase":"[^"]+"','"phase":"hostInput"'):sub(1,-2)
                refuses("invalid original B capture tail",function() route(complete..wrong) end)
            end
            local qpc_phase=link_head..'"h11Qpc":1,"phase":"'
            local before_phase=complete..qpc_phase
            local pre_phase_rows,pre_phase_view=route(before_phase)
            assert(#pre_phase_rows==2 and pre_phase_view==complete and
                src.digest(pre_phase_view)~=src.digest(before_phase))
            refuses("invalid original B capture tail",function() route(before_phase.."i") end)
            refuses("invalid original B capture tail",function() route(before_phase..'input"') end)
            local invalid_input=link_head..'"h11Qpc":42,'..input
            refuses("invalid original B capture tail",function() route(complete..invalid_input:sub(1,-2)) end)

            -- The app can emit frame-2 links before its frame-2 sample is written.
            local ahead_link=link_head..confirmed:gsub('"frame":1','"frame":2')
            local through_link=complete..ahead_link.."\n"
            local after_link=through_link..'{"kind":"frame","sequence":3,"elapsedNs":11,"frame":2,'
            local kept,kept_view=route(after_link)
            assert(#kept==3 and kept[2].frame==1 and kept[3].kind=="link" and kept[3].sequence==2 and
                kept[3].frame==2 and kept_view==through_link and src.digest(kept_view)~=src.digest(after_link))
            refuses("invalid original B capture tail",function()
                route(through_link..'{"kind":"frame","sequence":2,"elapsedNs":11')
            end)
            local input_missing_sequence=link_head..input:gsub('"inputSequence":1','"inputSequence":null')
            refuses("invalid original B capture tail",function() route(complete..input_missing_sequence:sub(1,-2)) end)
            local confirmed_with_sequence=link_head..confirmed:gsub('"inputSequence":null','"inputSequence":1')
            refuses("invalid original B capture tail",function() route(complete..confirmed_with_sequence:sub(1,-2)) end)
            for _,qpc in ipairs({"0","-1","9223372036854775808"}) do
                local invalid=next_frame:gsub("9223372036854775807",qpc):sub(1,-2)
                refuses("invalid original B capture tail",function() route(complete..invalid) end)
            end
        end
    end
    refuses("unterminated rejoin capture outside original B crash",function()
        reread(with_tail,"crash-rejoin-inside-timeout",false)
    end)
    refuses("unterminated rejoin capture outside original B crash",function()
        collected(with_tail,"concurrent-same-player","B")
    end)
    original.stopDiagnostics.crash.pid=original.pid+1
    refuses("unterminated rejoin capture outside original B crash",function()
        collected(with_tail,"crash-rejoin-inside-timeout","B")
    end)
    original.stopDiagnostics.crash.pid=original.pid
    original.stopDiagnostics.crash.capture=string.rep("0",32)
    refuses("unterminated rejoin capture outside original B crash",function()
        reread(with_tail,"crash-rejoin-moving-owner",true)
    end)
    original.stopDiagnostics.crash.capture=capture

    local rows,prefix=src.rejoin_capture(complete,data,"B",original,true)
    assert(#rows==2 and rows[2].sequence==1 and prefix==complete)
    rows,prefix=src.rejoin_capture(with_tail,data,"B",original,true)
    assert(#rows==2 and rows[2].sequence==1 and prefix==complete)
    assert(src.digest(with_tail)~=src.digest(prefix))
    refuses("invalid original B capture tail",function()
        src.rejoin_capture(complete..'{"kind":"frame","sequence":9,"elapsedNs":10',data,"B",original,true)
    end)
    refuses("invalid original B capture tail",function()
        src.rejoin_capture(complete..'{"kind":"frame","sequence":2,"elapsedNs":10,"corrupt":',data,"B",original,true)
    end)
    refuses("invalid original B capture tail",function()
        src.rejoin_capture(complete..'{"kind":"end","attempted":1}',data,"B",original,true)
    end)
    original.stopDiagnostics.crash.request=string.rep("c",32)
    refuses("unterminated rejoin capture outside original B crash",function()
        src.rejoin_capture(with_tail,data,"B",original,true)
    end)
    original.stopDiagnostics.crash.request=request
    original.closed=false
    refuses("unterminated rejoin capture outside original B crash",function()
        src.rejoin_capture(with_tail,data,"B",original,true)
    end)
    original.closed=true
    local footer='{"kind":"end","attempted":1,"written":1,"droppedRecords":0}\n'
    rows,prefix=src.rejoin_capture(complete..footer,data,"BClean",original,false)
    assert(#rows==3 and rows[3].kind=="end" and prefix==complete..footer)
    refuses("unterminated rejoin capture outside original B crash",function()
        src.rejoin_capture(with_tail,data,"BClean",original,true)
    end)
    refuses("unterminated rejoin capture outside original B crash",function()
        src.rejoin_capture(with_tail,data,"B",original,false)
    end)
    refuses("unterminated rejoin capture outside original B crash",function()
        src.rejoin_capture(with_tail,data,"B",{attempt=1,stop="Crash",exit=0,stopDiagnostics=original.stopDiagnostics},true)
    end)
    refuses("public record 2",function()
        src.rejoin_capture(header..partial.."\n"..frame,data,"B",original,true)
    end)
    refuses("bytes after complete original B capture",function()
        src.rejoin_capture(complete..footer..partial,data,"B",original,true)
    end)
    refuses("missing complete original B capture row",function()
        src.rejoin_capture(partial,data,"B",original,true)
    end)
end


local function passive_a_continuity(old,new,closure)
    local null=import("core.base.json",{anonymous=true}).purenull
    local a={peer=61,epoch=4,player=10,tick=308,sequence=5}
    local ret={sequence=24}
    local c={HostProcess=6,Lifecycle={AProcess=13,OriginalProcess=11,ReplacementProcess=12}}
    local state={bodyId=9,owner=null,revision=0,contacts=1,positionMm={100,0,0}}
    local observer={baseline={tick=309,epoch=a.epoch},inputs={},snapshots={}}
    local j={admissions={[old.epoch]=old,[new.epoch]=new,[a.epoch]=a},retired={},commits={},published={}}
    local function witness(tick,ordinal,line)
        j.commits[tick-1]={sequence=ordinal-1}
        j.commits[tick]={sequence=ordinal+1,snapshot=state}
        j.published[("%d/%d/%d"):format(a.peer,a.epoch,tick)]={sequence=ordinal,state=state}
        observer.snapshots[tick]={bodyId=9,owner=null,revision=0,contacts=1,
            positionMm={100,0,0},epoch=a.epoch,tick=tick,line=line}
    end
    witness(309,7,1)
    witness(394,21,2)
    witness(554,48,3)
    local function check(client)
        local admitted=motion.verify_original_a_admission("concurrent-same-player",c,j,old,new,client,394,src)
        return motion.verify_original_a_continuity(j,admitted,client,c,old,new,ret,
            394,554,state.bodyId,state,src)
    end
    local function positive()
        local refs=check(observer)
        assert(refs.Process==13 and refs.Peer==61 and refs.Epoch==4 and refs.Player==10 and
            refs.Admission==5 and refs.Baseline.Publication==7 and refs.Hold.Publication==21 and
            refs.Final.Publication==48 and refs.Final.RecipientLine==3 and
            closure.Status=="observed" and closure.ClosureSequence<refs.Final.Publication)
    end
    positive()
    refuses("unbound concurrent original A",function() check(nil) end)
    j.admissions[a.epoch]=nil
    refuses("Missing original A admission",function() check(observer) end)
    j.admissions[a.epoch]=a
    j.admissions[5]={peer=71,epoch=5,player=11,tick=310,sequence=9}
    refuses("additional peer",function() check(observer) end)
    j.admissions[5]=nil
    local key,foreign="61/4/554","51/4/554"
    j.published[foreign]=j.published[key]
    j.published[key]=nil
    refuses("missing rejoin source at 554",function() check(observer) end)
    j.published[key]=j.published[foreign]
    j.published[foreign]=nil
    positive()
end



local function passive_a_final_receipt()
    local data=import("data",{rootdir=path.join(os.scriptdir(),"../../../core"),anonymous=true})
    local expected={epoch=4,tick=554,line=23}
    local collected={epoch=4,tick=554,line=23}
    local c={AnchorTick=300,PassiveA=true,OriginalAFinal=collected,Lifecycle={AProcess=13}}
    local life={AProcess=13}
    local records={A={identity=13,baselineEpoch=4}}
    local a={Process=13,Epoch=4,Final={Tick=554,RecipientLine=23},AfterTransportClosure=true}
    local obs={SourceRefs={OriginalA=a}}
    local function check()
        review.verify_passive_a_final(c,life,records,expected,obs,data)
    end
    local function reject(row,key,value,reason)
        local original=row[key]
        row[key]=value
        refuses(reason,check)
        row[key]=original
        check()
    end
    check()
    local collection_error="original collection passive A final differs"
    local recipient_error="selected original A final recipient differs"
    reject(c,"PassiveA",nil,collection_error)
    reject(c,"PassiveA","true",collection_error)
    reject(c,"OriginalAFinal",nil,collection_error)
    reject(c,"OriginalAFinal","forged",collection_error)
    reject(collected,"line",24,collection_error)
    reject(collected,"epoch",5,collection_error)
    reject(a.Final,"RecipientLine",24,recipient_error)
    reject(a.Final,"Tick",553,recipient_error)
    reject(obs.SourceRefs,"OriginalA",nil,"missing selected original A motion")
    -- Agreement between copied records cannot move the original +254 cutoff.
    collected.tick,expected.tick,a.Final.Tick=553,553,553
    refuses(recipient_error,check)
    collected.tick,expected.tick,a.Final.Tick=554,554,554
    check()
end


local function old_transport_closure()
    local old={peer=41,epoch=2,player=9,sequence=10}
    local new={peer=51,epoch=3,player=9,sequence=30}
    local close={kind="replacementTransportClosed",oldPeer=41,oldEpoch=2,
        newPeer=51,newEpoch=3,player=9,sequence=31}
    local header={kind="authorityCapture",schemaVersion=1,process=6,runId=7,sessionId=7}
    local original={role="B",identity=11,attempt=1,pid=71,capture="old",baselineEpoch=2,stop="Clean"}
    local replacement={role="BClean",identity=12,attempt=2,pid=72,capture="new",baselineEpoch=3,log="client-b-clean.log"}
    local phase={signal="variant-replacement-final-recipient",role="BClean",process=12,
        attempt=2,epoch=3,log=replacement.log,tick=554,line=20}
    local alive={Kind="Barrier",Signal="original-stop-state",EvidenceId="process-state",
        State="Running",Role="BOriginal",Process=11,Attempt=1,Order=14}
    local context={session=7,records={Host={role="Host",identity=6},B=original,BClean=replacement},
        recipient=phase,beforeCleanup=alive,exitOrder=15}
    local final={Publication=50,Tick=554,RecipientLine=20}
    local function proof(rows)
        return motion.old_transport_closure({header=header,admissions={[2]=old,[3]=new},rows=rows},
            old,new,final,context)
    end
    local got=proof({close})
    assert(got.Status=="observed" and got.ClosureSequence==31 and got.OriginalAdmission==10 and
        got.ReplacementAdmission==30 and got.BeforePublication==50 and got.FinalRecipientLine==20 and
        got.OriginalProcess==11 and got.BeforeCleanupOrder==14)
    local data=import("data",{rootdir=path.join(os.scriptdir(),"../../../core"),anonymous=true})
    assert(review.verify_transport_reference(got,proof({close}),data)=="observed")
    passive_a_continuity(old,new,got)
    -- WS216: closure credit must remain tied to the actual same-run old/new B
    -- and final recipient. Restore each original before the next control.
    header.sessionId=8
    refuses("wrong overlap Host stream",function() proof({close}) end)
    header.sessionId=7
    assert(proof({close}).Status=="observed","restored Host session refused")
    original.capture=replacement.capture
    refuses("wrong overlap original role or epoch",function() proof({close}) end)
    original.capture="old"
    assert(proof({close}).Status=="observed","restored original capture refused")
    phase.process=original.identity
    refuses("invalid overlap final recipient boundary",function() proof({close}) end)
    phase.process=replacement.identity
    assert(proof({close}).Status=="observed","restored replacement recipient refused")
    original.baselineEpoch=new.epoch
    refuses("wrong overlap original role or epoch",function() proof({close}) end)
    original.baselineEpoch=old.epoch
    assert(proof({close}).Status=="observed","restored original baseline refused")
    local missing=proof({})
    assert(review.verify_transport_reference(missing,proof({}),data)=="unavailable")
    assert(review.verify_transport_reference(nil,nil,data)=="unavailable")
    local changed=proof({close})
    changed.ClosureSequence=32
    refuses("old transport closure differs on reread",function()
        review.verify_transport_reference(got,changed,data)
    end)
    refuses("old transport closure differs on reread",function()
        review.verify_transport_reference(got,nil,data)
    end)
    refuses("old transport closure differs on reread",function()
        review.verify_transport_reference(nil,got,data)
    end)
    refuses("old transport closure differs on reread",function()
        review.verify_transport_reference(missing,got,data)
    end)
    changed=proof({close})
    changed.Foreign=true
    refuses("old transport closure differs on reread",function()
        review.verify_transport_reference(got,changed,data)
    end)
    assert(proof({}).Reason=="missing completed old link observation")
    close.kind="retiredPeer"
    assert(proof({close}).Status=="unavailable")
    close.kind="replacementTransportClosed"
    for _,ordinal in ipairs({50,51}) do
        close.sequence=ordinal
        assert(proof({close}).Reason=="closure not ordered before witnessed final publication")
    end
    for _,ordinal in ipairs({29,30}) do
        close.sequence=ordinal
        refuses("replaced link closure did not follow admission",function() proof({close}) end)
    end
    close.sequence=31
    for _,field in ipairs({"oldPeer","oldEpoch","newPeer","newEpoch","player"}) do
        local value=close[field]
        close[field]=value+1
        refuses("foreign replaced link closure",function() proof({close}) end)
        close[field]=value
    end
    refuses("duplicate replaced link closure",function() proof({close,close}) end)
    header.process=60
    refuses("wrong overlap Host stream",function() proof({close}) end)
    header.process=6
    header.sessionId=70
    refuses("wrong overlap Host stream",function() proof({close}) end)
    header.sessionId=7
    original.baselineEpoch=3
    refuses("wrong overlap original role or epoch",function() proof({close}) end)
    original.baselineEpoch=2
    phase.epoch=2
    refuses("invalid overlap final recipient boundary",function() proof({close}) end)
    phase.epoch=3
    phase.line=21
    refuses("invalid overlap final recipient boundary",function() proof({close}) end)
    phase.line=20
    alive.State="Exited"
    assert(proof({close}).Reason=="original process not observed alive before cleanup")
    alive.State="Running"
    original.stop="ObservedExit"
    assert(proof({close}).Status=="unavailable")
    original.stop="Clean"
    alive.Process=12
    refuses("wrong original before-cleanup witness",function() proof({close}) end)
    alive.Process=11
    alive.Order=13
    refuses("wrong original before-cleanup witness",function() proof({close}) end)
end

function check(name)
    local scenarios={registry=registry,baseline=baseline,retirement=retirement,killed_b_capture_partial_tail=killed_b_capture_partial_tail}
    local fn=assert(scenarios[name],"unknown rejoin reader case")
    fn()
    if name=="retirement" then
        old_transport_closure()
        passive_a_final_receipt()
    end
    return true
end
