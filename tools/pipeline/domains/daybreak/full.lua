local path_guard=import("path_guard",{rootdir=os.scriptdir(),anonymous=true})
-- Distinct original D29 request and genuine native return. No expectation is an acceptance.
local json=import("core.base.json",{anonymous=true})
local pcall=import("lib.lua.pcall",{anonymous=true})
local function one(rows,test,on_duplicate)
    local found
    for _,row in pairs(rows) do
        if test(row) then
            if found and on_duplicate then on_duplicate() end
            assert(not found,"ambiguous original Full occurrence")
            found=row
        end
    end
    return found
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end;return true
end
local function closed_lines(file,consume)
    assert(type(file)=="string" and path.is_absolute(file) and os.isfile(file) and not os.islink(file) and os.filesize(file)<=67108864,"original closed Full source missing/oversized")
    path_guard.check(file,"redirected original Full source")
    local raw=io.readfile(file,{encoding="binary"});assert(raw=="" or raw:sub(-1)=="\n","incomplete original Full source line")
    local n=0;for line in raw:gmatch("([^\n]*)\n") do n=n+1;assert(#line<=65537,"oversized original Full source row");consume(line:gsub("\r$",""),n,file..":"..n) end
end
local function pin(v) return type(v)=="string" and #v==64 and v:match("^[0-9A-F]+$") and v~=string.rep("0",64) end
function selection(input,flags,core)
    local s=input.pins.D29StartupSelection
    local fields={SchemaVersion=true,Case=true,ScenarioSha256=true,MapSha256=true,SourceSha256=true,HookSha256=true,ReviewRef=true}
    assert(core.is_object(s) and s.SchemaVersion==1 and (s.Case=="FullDisplay" or s.Case=="AddonDenial") and
        type(s.ReviewRef)=="string" and s.ReviewRef:match("%S") and #s.ReviewRef<=256,"original independently reviewed D29 selection required")
    for k in pairs(s) do assert(fields[k],"unrelated original D29 selection field") end
    for _,k in ipairs({"ScenarioSha256","SourceSha256","HookSha256"}) do assert(pin(s[k]) and s[k]==input.pins[k],"D29 original correspondence differs") end
    assert(s.MapSha256=="49C0AF6B165AACD0A3B114179E892C09DA1BFF6C4115098447DDF4E957395838","original D29 map differs")
    if s.Case=="FullDisplay" then assert(flags["ordinary-full-fixture-sha256"]==s.ScenarioSha256,"explicit original ordinary Full fixture missing")
    else assert(not flags["ordinary-full-fixture-sha256"],"addon denial cannot select ordinary per-player display") end
    assert(os.getenv("WRECKSHOP_LOCAL_QUALIFICATION")=="1" and not os.getenv("WRECKSHOP_FRAME_CONTROL"),"original Full local qualification required")
    return s
end
function interrupted(start,stop,obs)
    local q=one(obs.journal,function(row) return row.kind=="workerQualification" and obs.decimal(row.incarnation)==obs.decimal(start.incarnation) end)
    local lost=one(obs.journal,function(row) return row.kind=="workerLost" and obs.decimal(row.incarnation)==obs.decimal(start.incarnation) end)
    return q and lost and q.outcome=="exited" and type(q.exitCode)=="number" and q.exitCode%1==0 and q.exitCode~=0 and
        q.refusal==json.purenull and q.failure==json.purenull and q.osErrorKind==json.purenull and
        obs.decimal(q.requestedIncarnation)==obs.decimal(start.incarnation) and
        obs.decimal(q.workerPid)==obs.decimal(start.workerPid) and obs.decimal(lost.workerPid)==obs.decimal(start.workerPid) and
        q.sequence>start.sequence and lost.sequence>q.sequence and (not stop or stop.sequence>lost.sequence)
end
function retirement(name,plan,records,sample,obs,report_failure)
    local function report(predicate)
        if type(report_failure)=="function" then pcall(report_failure,predicate) end
    end

    local crash=name=="b-crash-away"
    local original=assert(records[crash and "BClean" or "B"])
    local admission=assert(obs.admissions[original.baselineEpoch])
    local retired=one(obs.journal,function(row)
        return row.kind=="retiredPeer" and obs.decimal(row.epoch)==original.baselineEpoch
    end,function()
        report("full-retirement-ambiguous")
    end)
    if not retired then report("full-retirement-missing") end
    assert(retired,"original Full peer retirement missing")

    local matches=original.stop and original.stop.verdict==(crash and "crash-exit" or "client-local-disconnect") and
        obs.decimal(retired.peer)==obs.decimal(admission.peer) and obs.decimal(retired.player)==obs.decimal(admission.player) and
        retired.sequence>admission.sequence and retired.tick<=sample.tick and retired.reason==(crash and "timeout" or "clean")
    if not matches then report("full-retirement-tuple") end
    assert(matches,"original Full stop/retirement tuple differs")
    if crash then
        local expires=retired.timeoutSeconds==10 and retired.idleMilliseconds>=10000 and retired.tick<plan.AnchorTick+3440
        if not expires then report("full-crash-timeout-evidence") end
        assert(expires,"original Full peer expiry deadline/evidence differs")
    end
    return retired
end
function open(ctx,input,core,obs,records,phases,run,host,label,io_owner)
    local plan,request,request_sha,result
    local obj={files={},application_files={}}
    function obj.bind(p) assert(not plan and p.D29Exercise==input.d29.Case,"original Full plan differs");plan=p end
    function obj.submit()
        assert(plan and input.d29.Case=="FullDisplay" and not request and phases["b-first-join"],"Full request not in original B phase")
        local a,b=assert(records.A),assert(records.B)
        local aa,bb=assert(obs.admissions[a.baselineEpoch]),assert(obs.admissions[b.baselineEpoch])
        local source=assert(obs.commits[plan.AnchorSourceTick]);local bound=assert(phases["b-first-join"])
        assert(a.identity~=b.identity and host~=a.identity and host~=b.identity and a.baselineEpoch~=b.baselineEpoch and
            obs.decimal(aa.player)~=obs.decimal(bb.player) and aa.sequence<bb.sequence and bb.tick<=bound.tick and
            bound.process==b.identity and bound.tick<plan.AnchorTick+1214 and plan.AnchorTick-source.tick==2700,
            "original registered B/base source unavailable")
        for _,r in pairs(obs.journal) do assert(not(r.kind=="retiredPeer" and
            (obs.decimal(r.epoch)==a.baselineEpoch or obs.decimal(r.epoch)==b.baselineEpoch)),"original Full audience retired") end
        request={schema=1,mode="Full",scenario_sha256=input.pins.ScenarioSha256,
            expected={run=tostring(run),session=tostring(run),host=host,viewer_b=bb.player,anchor=plan.AnchorTick,
                fences={plan.AnchorTick+1280,plan.AnchorTick+1360,plan.AnchorTick+1440},
                trigger_ticks={plan.AnchorTick+1240,plan.AnchorTick+1320,plan.AnchorTick+1400}},
            admission={sequence=bb.sequence,tick=bb.tick,peer=bb.peer,epoch=bb.epoch,player=bb.player},
            anchor_source={sequence=source.sequence,tick=source.tick},anchor_lead_ticks=2700}
        -- Use the lossless original game codec for native UInt64s, not Lua tonumber.
        local file=path.join(ctx.work_dir,"full-request-source.json");obs.data.write(file,request)
        local raw=io.readfile(file,{encoding="binary"});assert(#raw<=4096,"original Full request oversized")
        request_sha=obs.digest(raw);assert(io_owner.submit(raw));obj.request=request;obj.requestSha256=request_sha;obj.source_file=file
        assert(hash.sha256(file):upper()==request_sha,"original submitted Full request bytes changed")
        obj.files[file]=request_sha;obj.application_files[file]=request_sha
        return true
    end
    function obj.read_closed(rows)
        if input.d29.Case~="FullDisplay" then return true end
        assert(request and rows.Host and rows.Host.cleanup_failed==false and rows.Host.held==false and
            rows.Host.accounting_complete==true and rows.Host.capture_status.final==true,"actual original Host closure missing")
        assert(hash.sha256(obj.source_file):upper()==request_sha,"original Full request-source bytes changed")
        local raw=io_owner.read_closed(true);result=obs.data.decode(raw,"original native Full return")
        local id=result.identity;local event=assert(obs.journal[result.sequence],"original native Full verdict event missing")
        assert(id and obs.decimal(id.run_id)==tostring(run) and obs.decimal(id.session_id)==tostring(run) and
            obs.decimal(id.process)==tostring(host) and id.role=="authority" and result.sequence>0 and
            result.source_sha256==request_sha and result.scenario_sha256==input.pins.ScenarioSha256 and
            event.kind=="viewerDisplaySettings" and event.sequence==result.sequence and event.tick==result.tick and
            event.sourceSha256==request_sha and event.scenarioSha256==result.scenario_sha256 and
            event.admissionSequence==request.admission.sequence and event.anchorSourceSequence==request.anchor_source.sequence and
            event.sequence>request.admission.sequence and event.sequence>request.anchor_source.sequence and
            event.tick>=request.admission.tick and event.tick<request.expected.trigger_ticks[1],
            "Full native return is not its original same-source retained event")
        local result_file=path.join(ctx.work_dir,"full-native-return.json")
        obs.data.write(result_file,result)
        -- Pins originate at this actual producer publication, not at later decode.
        local result_sha=obs.digest(io.readfile(result_file,{encoding="binary"}))
        assert(hash.sha256(result_file):upper()==result_sha,"original Full return publication changed")
        obj.resultSha256=result_sha;obj.result_file=result_file
        obj.files[result_file]=result_sha;obj.application_files[result_file]=result_sha
        assert(result.outcome and result.outcome.kind=="Ok" and result.outcome.reason==nil and event.result=="accepted" and event.reason==nil and
            equal(result.outcome.accepted,request.expected) and obs.decimal(event.viewer)==obs.decimal(request.expected.viewer_b) and
            obs.decimal(event.bPeer)==obs.decimal(request.admission.peer) and obs.decimal(event.bEpoch)==obs.decimal(request.admission.epoch) and
            event.anchorTick==plan.AnchorTick and equal(event.triggerTicks,request.expected.trigger_ticks) and equal(event.fences,request.expected.fences),
            "actual native Full settings refused or differ")
        -- Native DisplayStep::wire_name is lower camel case; public plan labels remain unchanged.
        for i,name in ipairs({"hidePosition","hideContact","restore"}) do
            local trigger=request.expected.trigger_ticks[i]
            local target=trigger+1;local fence=request.expected.fences[i]
            local committed=assert(obs.commits[trigger],"original display trigger commit missing")
            local scheduled=assert(one(obs.journal,function(r) return r.kind=="viewerDisplayScheduled" and r.step==name end))
            local applied=assert(one(obs.journal,function(r) return r.kind=="viewerDisplay" and r.step==name end))
            assert(target<fence and scheduled.sequence>event.sequence and scheduled.sequence>committed.sequence and
                applied.sequence>scheduled.sequence and
                scheduled.admissionSequence==request.admission.sequence and scheduled.targetTick==target and
                scheduled.stagedAfterTick==trigger and scheduled.anchorTick==plan.AnchorTick and
                obs.decimal(scheduled.player)==obs.decimal(request.expected.viewer_b) and applied.targetTick==target and
                applied.tick==target and applied.outcome=="applied" and applied.anchorTick==plan.AnchorTick and
                obs.decimal(applied.player)==obs.decimal(request.expected.viewer_b),"original Full transition missing/missed")
        end
        return result
    end
    function obj.workers(starts,stops,controls)
        local evidence={};local completions={};local validations={};local exchanges={}
        for _,row in pairs(obs.journal) do
            if row.kind=="validatedWorkerReply" then validations[obs.decimal(row.incarnation).."/"..obs.decimal(row.requestId)]=row
            elseif row.kind=="worker" then exchanges[obs.decimal(row.incarnation).."/"..obs.decimal(row.requestId)]=row end
        end
        for key,start in pairs(starts) do
            local inc=obs.decimal(start.incarnation);local pid=obs.decimal(start.workerPid)
            assert(inc~="0" and pid~="0" and key==pid.."/"..inc and start.kind=="workerReady" and
                obs.journal[start.sequence]==start,"original worker readiness occurrence differs")
            -- Match supervisor::FIRST_INCARNATION, not first observed Ready:
            -- failed spawn/load attempts also consume its process-global counter.
            local leaf=inc=="1" and "worker.log" or "worker.log.incarnation-"..inc
            local file=path.join(ctx.work_dir,leaf);local rows={};local footer
            closed_lines(file,function(line,n,ref)
                local row=obs.data.decode(line,"original Full worker source");row.originalRef=ref
                assert(row.schemaVersion==1 and obs.decimal(row.incarnation)==inc and obs.decimal(row.pid)==pid,"Full worker source belongs to another original")
                if row.kind=="worker_footer" then assert(not footer,"duplicate original worker footer");footer=row
                else
                    assert(not footer and row.kind=="worker_completion" and row.sequence==#rows+1,"original worker completion sequence differs")
                    table.insert(rows,row);local id=inc.."/"..row.requestId;assert(not completions[id],"original worker request reused");completions[id]=row
                    local e=assert(exchanges[id],"original worker completion lacks native exchange")
                    assert(obs.decimal(e.workerPid)==pid and e.requestTick==row.requestTick and e.sequence>start.sequence,"original worker exchange/source differs")
                end
            end)
            if footer then assert(footer.droppedRecords==0 and footer.writtenRecords==#rows and footer.attemptedRecords==#rows,"original Full worker stream dropped records") end
            local stop=stops[key]
            if stop and stop.clean then assert(footer and footer.complete and footer.droppedRecords==0 and footer.writtenRecords==#rows and footer.attemptedRecords==#rows,"original clean worker footer incomplete")
            else assert(interrupted(start,stop,obs),"original unclean worker lacks actual deliberate qualification") end
            table.insert(evidence,{pid=start.workerPid,incarnation=start.incarnation,source=file,sourceLeaf=leaf,sha256=hash.sha256(file):upper(),
                ready=start.originalRef,stop=stop and stop.originalRef or json.purenull,footer=footer or json.purenull,complete=footer and footer.complete or false})
        end
        if input.d29.Case=="AddonDenial" then
            local onset=assert(obs.commits[plan.AnchorTick+1361]);assert(onset.began==true,"original denied-contact physical onset missing")
            local denied=0
            for id,e in pairs(exchanges) do
                if e.requestTick>=plan.AnchorTick+1361 and e.requestTick<=plan.AnchorTick+1376 and e.sequence>onset.sequence then
                    local sample=assert(completions[id]);local validated=assert(validations[id])
                    assert(e.outcome=="reply" and sample.outcome=="reply" and obs.decimal(e.returnedRequestId)==sample.requestId and
                        obs.decimal(e.returnedIncarnation)==obs.decimal(sample.incarnation) and sample.requestContact==0 and sample.contactAck==0 and
                        validated.contactAck==false and validated.contact==json.purenull and validated.tick==e.tick and validated.sequence>e.sequence,
                        "original addon denial lacks matched real guest-caused refusal")
                    denied=denied+1
                end
            end
            assert(denied>0,"original denied-contact exchange missing")
            for _,offset in ipairs({1280,1440}) do
                local e=assert(one(exchanges,function(r) return r.requestTick==plan.AnchorTick+offset end));local sample=assert(completions[obs.decimal(e.incarnation).."/"..obs.decimal(e.requestId)])
                local x=assert(obs.commits[e.requestTick-1]).snapshot.positionMm[1]
                assert(x~=0 and sample.requestXmm==(offset==1280 and 0 or x),"actual original masked/restored guest position missing")
            end
            for _,row in pairs(obs.journal) do
                assert(row.kind~="viewerDisplaySettings" and row.kind~="viewerDisplayScheduled" and row.kind~="viewerDisplay","separate addon denial reused display evidence")
                if (row.kind=="committedCue" or row.kind=="publishCue") and row.tick>=plan.AnchorTick+1361 and row.tick<=plan.AnchorTick+1469 then
                    raise("denied or backfilled native contact cue")
                end
            end
        end
        local observed={}
        closed_lines(records.Host.stderr,function(line,n,ref)
            if line:match("^host_validator_fixture ") then
                local name=line:match("^host_validator_fixture control=([a-z%-]+) ")
                local receipt=one(controls,function(r) return r.Control==name end)
                assert(receipt and (name=="expired-generation" or name=="bad-second-command" or name=="bad-worker-reply"),"unselected original Host fixture")
                local tick=tonumber(line:match(" tick=(%d+) "));assert(tick and tick>=receipt.Tick and tick<=plan.Signals[name].Tick,"original Host refusal outside bound")
                assert(name=="expired-generation" and line:match(" refusal=Some%(Stale%)$") or
                    name~="expired-generation" and line:match(" refusal=Reply unchanged=true$"),"original negative fixture did not refuse unchanged")
                assert(not observed[name],"ambiguous original negative fixture");observed[name]=ref
            end
        end)
        for _,name in ipairs({"expired-generation","bad-second-command","bad-worker-reply"}) do assert(observed[name],"original negative outcome missing") end
        return evidence
    end
    function obj.verify(oracle)
        assert(plan and #oracle==25,"original Full oracle missing")
        local roles={["A:1"]="A",["B:1"]="B",["B:2"]="BClean",["B:3"]="BCrash"}
        local deliveries=0;local previous_ticks={};local cues={};local cue_ids={}
        for role,record in pairs(records) do if role~="Host" and role~="Blank" then
            cues[role]={};cue_ids[role]={}
            closed_lines(record.stdout,function(line,n,ref)
                if line:match("^client_cue ") then local f=obs.fields(line);assert(f.epoch==record.baselineEpoch and f.id and f.id:match("^[1-9]%d*$") and
                    not cue_ids[role][f.id],"original Full cue identity/epoch reused");cue_ids[role][f.id]=true
                    table.insert(cues[role],{tick=assert(tonumber(f.tick)),originalRef=ref,line=n}) end
            end)
        end end
        local original_a,original_b=assert(obs.admissions[records.A.baselineEpoch]),assert(obs.admissions[records.B.baselineEpoch])
        for _,expected in ipairs(oracle) do
            local phase=assert(phases[expected.Id]);local tick=phase.tick
            local commit=assert(obs.commits[tick]);local state=commit.snapshot
            local owner
            if expected.Owner=="A" then owner=obs.decimal(original_a.player)
            elseif expected.Owner=="B" then owner=obs.decimal(original_b.player)
            else assert(expected.Owner=="none","unreviewed original Full owner") end
            local actual_owner=state.owner~=json.purenull and state.owner~=nil and obs.decimal(state.owner) or nil
            assert(state.positionMm[1]==expected.Xmm and state.contacts==plan.Expected[expected.Id].Hits and actual_owner==owner,"original Full canonical outcome differs")
            for _,participant in ipairs(expected.To) do
                local record=assert(records[roles[participant]]);local sample=one(assert(obs.client_rows(record,record.stop_mode=="Clean")),function(s) return s.tick==tick end)
                assert(sample,"original Full recipient checkpoint missing")
                local hide=input.d29.Case=="FullDisplay" and participant=="B:1"
                local x=hide and expected.HidePosition and 0 or expected.Xmm
                local hits=hide and expected.HideContact and 0 or plan.Expected[expected.Id].Hits
                assert(sample.process==record.identity and sample.epoch==record.baselineEpoch and sample.positionMm[1]==x and
                    sample.owner==owner and sample.contacts==hits and sample.bodyId==obs.decimal(state.bodyId) and
                    sample.revision==obs.decimal(state.revision) and sample.positionMm[2]==state.positionMm[2] and sample.positionMm[3]==state.positionMm[3],"original Full per-recipient checkpoint differs")
                local lower=previous_ticks[participant] or -1;local count=0
                for _,cue in ipairs(cues[record.role]) do if cue.tick>lower and cue.tick<=tick then count=count+1 end end
                local begins=expected.Begins
                if expected.Baseline then for _,r in ipairs(expected.Baseline) do if r==participant:sub(1,1) then begins=0 end end end
                if input.d29.Case=="FullDisplay" and participant=="B:1" and expected.HideContact then begins=0 end
                if input.d29.Case=="AddonDenial" and expected.Id=="contact-hidden" then begins=0 end
                assert(count==begins,"original Full cue count/absence differs from separate authored case")
                previous_ticks[participant]=tick;deliveries=deliveries+1
            end
        end
        assert(deliveries==44,"original Full delivery inventory differs")
        return {status="original-Full-sources-retained; independent-closed-review-required",case=input.d29.Case,
            requestSha256=request_sha,nativeVerdict=result,checkpoints=25,deliveries=deliveries}
    end
    function obj.abort() if io_owner then return io_owner.abort() end;return true end
    return obj
end