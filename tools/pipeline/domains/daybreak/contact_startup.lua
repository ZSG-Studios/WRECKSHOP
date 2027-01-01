-- Separate supervised ContactDenial. Allocation is never assigned-slot or scope proof.
local pcall=import("lib.lua.pcall",{anonymous=true})
local json=import("core.base.json",{anonymous=true})
local function text(v) return type(v)=="string" and v:match("%S") and #v<=512 end
local function pin(v) return type(v)=="string" and #v==64 and v:match("^[0-9A-F]+$") end
local function token(v)
    if type(v)=="number" and v>0 and v%1==0 and v<=9007199254740991 then return string.format("%.0f",v) end
    local raw=type(v)=="table" and v[false]
    if type(raw)=="string" and raw:match("^[1-9]%d*$") and (#raw<20 or #raw==20 and raw<="18446744073709551615") then return raw end
end
-- A client that quits after asking for its contact image, but before the pixels
-- arrive, loses the image and exits nonzero. The client prints this line once
-- the image is written. Both clients share one 5 s wait that never passes the
-- session deadline. Expiry is not a failure here and never proves an image.
-- check() raises for an exited client, a lost Host or a spent budget.
function await_contact_images(records,read_lines,check,clock,sleep,deadline)
    local marker="client_frame_readback kind=contact "
    local limit=math.min(deadline,clock()+5000)
    local images={A="missing",B="missing"}
    while true do
        check()
        for role in pairs(images) do
            -- The reader hands over complete lines only.
            read_lines(records[role].stdout,function(line)
                if line:sub(1,#marker)==marker then images[role]="seen" end
            end,false)
        end
        local left=limit-clock()
        if images.A=="seen" and images.B=="seen" or left<=0 then return images end
        sleep(math.min(25,left))
    end
end
-- cue_coverage and gameplay/contact/physical.lua require each client to have
-- reached the final authority tick, so neither is stopped before its own
-- stdout, which it flushes by line, shows that tick.
function await_client_ticks(records,client_rows,final,check,clock,sleep,deadline)
    local limit=math.min(deadline,clock()+30000)
    while true do
        check()
        local late
        for _,role in ipairs({"A","B"}) do
            local rows=client_rows(records[role])
            local last=rows and rows[#rows]
            if not (last and last.tick>=final) then late=role;break end
        end
        if not late then return end
        local left=limit-clock()
        assert(left>0,"original contact client "..late.." did not reach the final authority tick")
        sleep(math.min(25,left))
    end
end
-- Ticks from the observed Host tick to the encounter anchor (WS-106). This is
-- start-up time only: both clients start in turn with ordinary images. The
-- pinned vector keeps its own 300-tick minimum, and each baseline must still
-- precede A's first offer.
function anchor_lead() return 4500 end
-- Wait out the rest of that start-up time. The limit is the time the remaining
-- ticks need plus 30 s, never past the session deadline. The checks after the
-- anchor keep their own limits.
function await_anchor(host,plan,check,clock,sleep,deadline)
    local remaining=math.max(0,plan.AnchorTick-host.latest_tick)
    local limit=math.min(deadline,clock()+math.ceil(remaining*1000/plan.TickRateHz)+30000)
    while true do
        check()
        if host.latest_tick>=plan.AnchorTick then return end
        local left=limit-clock()
        assert(left>0,"original contact Host did not reach its anchor")
        sleep(math.min(25,left))
    end
end
function prepare_contact(ctx,input,flags,deadline,data)
    assert(ctx.host=="windows" and input.mode=="ContactDenial" and not input.trial and data and
        input.contact and flags["contact-denial-fixture-sha256"]==input.contact.fixture and
        not flags["ordinary-full-fixture-sha256"] and input.frame_control_requested==false,
        "separate explicit ContactDenial selection required")
    local opt={rootdir=ctx.root,anonymous=true}
    local plan=import("tools.pipeline.domains.gameplay.contact.plan",opt)
    local sources=import("tools.pipeline.domains.gameplay.session.sources",opt)
    local originals=import("tools.pipeline.domains.daybreak.contact_originals",opt)
    local review=input.pins.ContactDenialSetupReview
    assert(data.is_object(review) and review.SchemaVersion==1 and review.Kind=="ReviewedOriginalGameSetup" and
        review.VectorSha256==input.contact.fixture and review.SourceSha256==input.pins.SourceSha256 and
        review.HookSha256==input.pins.HookSha256 and pin(review.SourceSha256) and pin(review.HookSha256) and
        review.PlayerA==1 and review.PlayerB==2,"independently reviewed original provisioning setup required")
    for _,key in ipairs({"StartupRef","OwnerReleaseRef","SlotReviewRef"}) do assert(text(review[key]),"missing independent original setup reference") end
    -- This must be an actual separately observed local scope from the original
    -- supervisor, not issuance or a derived boot/device/process identifier.
    local scope=ctx.contact_scope_observation
    assert(type(ctx.launch_record)=="table" and type(scope)=="table" and scope.Owner==ctx.launch_record and scope.Platform=="Windows" and scope.Clock=="QPC" and
        token(scope.Token) and text(scope.ObservationRef) and text(scope.DomainRef) and
        scope.ObservationRef~=review.StartupRef and scope.ObservationRef~=review.SlotReviewRef,
        "original separate supervisor scope observation unavailable before Prepare")
    local original_token,domain_ref,scope_ref=token(scope.Token),scope.DomainRef,scope.ObservationRef
    local hooks={scope="windows-live-contact-denial"}
    local o,selection,anchor,scenario,script,opening,opening_ref,first_ref,closed_ref
    local retained_sources,wire_requests={},{}
    local function bytes_file(file,raw)
        assert(not os.exists(file) and not os.islink(file),"preserving original ContactDenial source")
        local f=assert(io.open(file,"wb"));local ok=pcall(function() f:write(raw) end)
        local done,result=pcall(f.close,f);assert(ok and done and result==true,"ContactDenial original writer did not close")
        assert(io.readfile(file,{encoding="binary"})==raw,"original ContactDenial published bytes differ")
        local ref={Path=file,Sha256=hash.sha256(file):upper()};table.insert(retained_sources,ref);return ref
    end
    local function publish(leaf,value)
        local file=path.join(ctx.work_dir,leaf);assert(not os.exists(file),"preserving original ContactDenial observation")
        data.write(file,value);local ref={Path=file,Sha256=hash.sha256(file):upper()};table.insert(retained_sources,ref);return ref
    end
    local function unchanged()
        input.verify()
        assert(ctx.contact_scope_observation==scope and scope.Owner==ctx.launch_record and
            token(scope.Token)==original_token and scope.DomainRef==domain_ref and scope.ObservationRef==scope_ref and token(selection.WindowsInstance)==original_token and selection.QpcDomainRef==domain_ref,
            "original ContactDenial scope source replaced")
        for _,ref in ipairs(retained_sources) do assert(hash.sha256(ref.Path):upper()==ref.Sha256,"original ContactDenial retained source changed") end
    end
    function hooks.initialize(owner)
        o=owner;assert(o.obs.data==data,"ContactDenial source codec substituted")
        selection={Mode="ContactDenial",Addon="movement-rust",RunId=o.label,Run=o.run,Session=o.run,
            HostProcess=o.captures.Host,PlayerA=review.PlayerA,PlayerB=review.PlayerB,VectorSha256=review.VectorSha256,
            StartupRef=review.StartupRef,OwnerReleaseRef=review.OwnerReleaseRef,SlotReviewRef=review.SlotReviewRef,
            WindowsInstance=data.decode(original_token,"original observed scope token"),QpcDomainRef=domain_ref}
        o.selection=selection;ctx.daybreak_contact_original={Owner=ctx.launch_record,Selection=selection,Scope=scope}
        o.provider.plan={SchemaVersion=1,Mode=input.mode,Subject=o.stock.Subject,Experience="movement",Signals={},Steps={},Scripts={},
            ProtectedControls={},Expected={},BeforeB="contact-a-owned"}
    end
    local function guard() o.budget();assert(scope==ctx.contact_scope_observation and scope.Owner==ctx.launch_record and token(scope.Token)==original_token and scope.DomainRef==domain_ref and scope.ObservationRef==scope_ref and token(selection.WindowsInstance)==original_token and selection.QpcDomainRef==domain_ref,"original scope source replaced") end
    local function await(ops,read,message)
        local limit=math.min(deadline,os.mclock()+30000)
        while true do
            guard();ops.check();o.scan();local result=read();if result then return result end
            assert(os.mclock()<limit,message);os.sleep(25)
        end
    end
    local function proof(name,r,ref)
        return {name=name,role=r.role,attempt=r.attempt,pid=r.pid,capture=r.native_capture,sha256=ref.Sha256,contact=ref}
    end
    function hooks.role_request(role,request)
        guard();assert(role=="Host" or role=="A" or role=="B","unselected contact role")
        assert(role=="Host" or scenario and (role~="B" or opening),"contact client requested before original anchor/assignment")
        local hostpid=role=="Host" and 0 or assert(o.records.Host).pid
        local sha=role=="Host" and "-" or scenario.Plan.ClientA.Sha256
        request.envs.WRECKSHOP_CONTACT_DENIAL_SELECTION=table.concat({"1","SupervisedContactDenial",o.label,
            tostring(o.run),tostring(o.run),tostring(o.captures.Host),tostring(o.captures[role]),role,"1",
            original_token,tostring(hostpid),review.VectorSha256,sha},"|")
        if role=="A" then
            assert(request.launched and request.launched.Script==script.Path and request.launched.ScriptSha256==script.Sha256,
                "original contact A script substituted")
        elseif role=="B" then assert(not request.launched.Script and o.records.Host.latest_tick<scenario.Plan.FirstOfferTick,"passive contact B script or original first-offer window differs") end
        wire_requests[role]={request=request,wire=request.envs.WRECKSHOP_CONTACT_DENIAL_SELECTION}
    end
    function hooks.confirm_start(role,request)
        guard();local original=assert(wire_requests[role],"original contact request not retained")
        assert(original.request==request and request.envs.WRECKSHOP_CONTACT_DENIAL_SELECTION==original.wire,
            "original contact startup metadata substituted")
        unchanged();return true
    end
    function hooks.barrier(name,r,ops)
        if name=="host-ready" then
            assert(r.role=="Host" and not first_ref,"repeated contact Host barrier")
            local row=await(ops,function()
                if not r.online then return end
                local selected=o.obs.commits[r.latest_tick];if selected and selected.tick>0 then return selected end
            end,"original contact Host lane observation unavailable")
            anchor={RunId=o.label,Run=o.run,Session=o.run,HostProcess=r.identity,ObservedTick=row.tick,
                AnchorTick=row.tick+anchor_lead(),HostObservationRef=row.originalRef}
            local why;scenario,why=plan.caller(selection,anchor);assert(scenario,why)
            o.scenario=scenario
            script=bytes_file(path.join(ctx.work_dir,scenario.Plan.ClientA.FileName),scenario.Plan.ClientA.Bytes)
            local p=o.provider.plan;p.AnchorTick=anchor.AnchorTick;p.AnchorSourceTick=row.tick;p.AnchorLeadTicks=anchor_lead()
            p.FinalTick=scenario.Plan.FinalAuthorityTick
            p.Scripts={{Participant="A:1",Path=script.Path,Sha256=script.Sha256}}
            p.Steps={{Action="Start",Role="Host",Attempt=1},{Action="Start",Role="A",Attempt=1,Script=script.Path,ScriptSha256=script.Sha256},
                {Action="Start",Role="B",Attempt=1},{Action="Stop",Role="B",Mode="Clean"},{Action="Stop",Role="A",Mode="Clean"},{Action="Stop",Role="Host",Mode="Clean"}}
            data.write(path.join(ctx.work_dir,"materialized-plan.json"),p)
            first_ref=publish("contact-host-original.json",{Selection=selection,Anchor=anchor})
            o.phases[name]=row;return proof(name,r,first_ref)
        end
        assert(name=="contact-a-owned" and r.role=="A" and scenario and not opening,"unexpected contact ownership barrier")
        local found=await(ops,function() return originals.read(o,"A",false) end,"original A parsed/connected/assigned source unavailable")
        assert(o.records.Host.latest_tick<scenario.Plan.FirstOfferTick,"original A assignment missed first authored offer")
        opening={Authority=bytes_file(path.join(ctx.work_dir,"contact-opening-authority.jsonl"),found.AuthorityPrefix),
            Capture=bytes_file(path.join(ctx.work_dir,"contact-opening-A.jsonl"),found.CapturePrefix),Script=script,
            Registration=found.Registration,OriginalA=found.OriginalA}
        sources.contact_originals(data,selection,anchor,opening)
        opening_ref=publish("contact-a-original.json",opening);ctx.daybreak_contact_original.Opening=opening
        o.phases[name]={process=r.identity,originalRef=found.Registration.SlotWitnessRef,tick=found.Registration.SlotTick}
        return proof(name,r,opening_ref)
    end
    local function baseline(role,ops)
        local r=assert(o.records[role])
        return await(ops,function()
            for _,row in ipairs(o.obs.client_rows(r) or {}) do
                if row.baseline then
                    assert(row.tick<=scenario.Plan.FirstOfferTick,"original contact baseline missed first authored offer")
                    assert(not r.baselineEpoch or r.baselineEpoch==row.epoch,"contact baseline rebound")
                    r.baselineEpoch=row.epoch
                    ctx.daybreak_contact_original.Baselines=ctx.daybreak_contact_original.Baselines or {}
                    local prior=ctx.daybreak_contact_original.Baselines[role]
                    assert(not prior or prior==row,"original contact baseline source replaced")
                    ctx.daybreak_contact_original.Baselines[role]=row;return row
                end
            end
        end,"original contact baseline unavailable")
    end
    function hooks.execute(ops)
        ops.start("Host",1);ops.barrier("Host","host-ready")
        ops.start("A",1);ops.barrier("A","contact-a-owned");ops.start("B",1)
        baseline("A",ops);baseline("B",ops)
        await_anchor(o.records.Host,scenario.Plan,function() guard();ops.check();o.scan() end,os.mclock,os.sleep,deadline)
        await(ops,function() return o.records.Host.latest_tick>=scenario.Plan.FinalAuthorityTick and o.obs.commits[scenario.Plan.FinalAuthorityTick] end,
            "original contact final authority observation unavailable")
        -- Actual assigned B remains independent; never take slot from its role.
        await(ops,function() return originals.read(o,"B",false) end,"original passive B assignment unavailable")
        -- This reader keeps its own offset, so it takes no line from o.obs.
        local reader=import("tools.pipeline.domains.daybreak.observations",{rootdir=ctx.root,anonymous=true}).open(ctx,o.core,data)
        ctx.launch_record.daybreakContactImages=await_contact_images(o.records,reader.read_lines,
            function() guard();ops.check();o.scan() end,os.mclock,os.sleep,deadline)
        assert(reader.close(),"original contact image reader did not close")
        await_client_ticks(o.records,o.obs.client_rows,scenario.Plan.FinalAuthorityTick,
            function() guard();ops.check();o.scan() end,os.mclock,os.sleep,deadline)
        ops.stop("B","Clean");ops.stop("A","Clean");ops.stop("Host","Clean");return true
    end
    -- Closed original streams can establish cue coverage, never guest read
    -- refusal/restoration. Preserve the complete inventory even when it fails.
    local function cue_coverage(closed)
        local raw=sources.read(closed.Authority.Path,closed.Authority.Sha256,false,67108864)
        local j=sources.journal(raw,data,selection.Session,selection.HostProcess,true,selection.Run)
        local t=anchor.AnchorTick
        local denied,restored=j.commits[t+63],j.commits[t+102]
        local coverage={RunId=selection.RunId,Run=selection.Run,Session=selection.Session,HostProcess=selection.HostProcess,
            HostObservationRef=anchor.HostObservationRef,AnchorTick=t,Authority=closed.Authority,
            EvidenceLayer="original-cue-coverage-only; no-read-verdict",DeniedReadRef=json.purenull,RestoredReadRef=json.purenull,
            Committed=data.array(),Publications=data.array(),Acknowledgements=data.array(),Clients={},Complete=false}
        for _,r in ipairs(j.rows) do
            if r.kind=="committedCue" or r.kind=="publishCue" or r.kind=="validatedWorkerReply" and r.contact~=json.purenull and r.contact~=nil then
                local item={Sequence=r.sequence,Tick=r.tick,Ref=closed.Authority.Path..":"..(r.sequence+1),Record=r}
                local list=r.kind=="committedCue" and coverage.Committed or r.kind=="publishCue" and coverage.Publications or coverage.Acknowledgements
                list[#list+1]=item
            end
        end
        local cue=coverage.Committed[1] and coverage.Committed[1].Record
        local ack=coverage.Acknowledgements[1] and coverage.Acknowledgements[1].Record
        local complete=denied and restored and denied.began==true and restored.began==true and denied.sequence~=restored.sequence and
            denied.snapshot.bodyId==restored.snapshot.bodyId and #coverage.Committed==1 and #coverage.Publications==2 and
            #coverage.Acknowledgements==1 and cue.tick==t+103 and ack.tick==t+103 and ack.contactAck==true and
            ack.contact.beginTick==t+102 and ack.contact.bodyId==restored.snapshot.bodyId and ack.contact.cueId==cue.id and
            restored.sequence<ack.sequence and ack.sequence<cue.sequence
        for _,role in ipairs({"A","B"}) do
            local entry=closed[role];local r=entry.Registration
            local client=sources.client(sources.lines(sources.read(entry.Log.Path,entry.Log.Sha256,false,67108864)),data)
            local publications=data.array()
            for _,p in ipairs(coverage.Publications) do if p.Record.peer==r.Peer and p.Record.epoch==r.Epoch then publications[#publications+1]=p end end
            local delivery=client.cues[1];local publication=publications[1] and publications[1].Record
            local through,identity_bound=0,true
            for tick,snapshot in pairs(client.snapshots) do
                through=math.max(through,tick)
                if not restored or snapshot.bodyId~=restored.snapshot.bodyId or snapshot.epoch~=r.Epoch then identity_bound=false end
            end
            coverage.Clients[role]={Process=r.Process,Peer=r.Peer,Epoch=r.Epoch,Log=entry.Log,Capture=entry.Capture,
                Cues=data.array(client.cues),Publications=publications,ObservedThrough=through}
            complete=complete and identity_bound and #client.cues==1 and #publications==1 and delivery.id==cue.id and delivery.tick==t+103 and
                delivery.deliveredThrough>=t+103 and delivery.deliveredThrough<=scenario.Plan.FinalAuthorityTick and
                through>=scenario.Plan.FinalAuthorityTick and publication.id==cue.id and publication.tick==t+103 and
                cue.sequence<publication.sequence and publication.sequence<assert(j.commits[t+103]).sequence
        end
        if denied and restored then
            coverage.BodyId=restored.snapshot.bodyId;coverage.DeniedBeginRef="authority:"..denied.sequence
            coverage.RestoredBeginRef="authority:"..restored.sequence
        end
        coverage.Complete=complete==true
        local ref=publish("contact-cue-coverage.json",coverage)
        ctx.daybreak_contact_original.CueCoverage=ref
        if coverage.Complete then ctx.daybreak_contact_original.CueCoverageRef=ref.Path.."@"..ref.Sha256 end
    end
    function hooks.complete(rows)
        unchanged();assert(rows.Host and rows.A and rows.B and rows.Host.code==0 and rows.A.code==0 and rows.B.code==0,
            "original contact roles did not close cleanly")
        local a,b=originals.read(o,"A",true),originals.read(o,"B",true)
        assert(a and b and opening,"original contact closed registrations unavailable")
        -- Independent closed reviews are acquired only after actual closure. No
        -- callback or requested selection supplies its own accepted review.
        local raw_closed={CaptureRef=json.purenull,OriginalDirectory=ctx.work_dir,Authority={Path=o.records.Host.authority,Sha256=o.records.Host.sourceSha256},Script=script,
            Selection=selection,Anchor=anchor,Opening=opening_ref,Baselines=ctx.daybreak_contact_original.Baselines,Status="pending-independent-closure-review",
            LifetimeReview=json.purenull,SharedScopeReview=json.purenull,A={},B={}}
        for _,role in ipairs({"A","B"}) do
            local r=o.records[role];raw_closed[role]={Registration=(role=="A" and a or b).Registration,
                Log={Path=r.stdout,Sha256=r.stdoutSha256},Capture={Path=r.capture,Sha256=r.sourceSha256},
                Terminal={Path=path.join(r.directory,"terminal.json"),Sha256=r.terminalSha256}}
        end
        ctx.daybreak_contact_original.Closed=publish("contact-closed-pending.json",raw_closed)
        cue_coverage(raw_closed)
        ctx.daybreak_contact_original.ReadEvidence=import("tools.pipeline.domains.daybreak.contact_reads",opt).collect(o,publish)
        if ctx.observe_contact_closure~=nil then
            assert(type(ctx.observe_contact_closure)=="function","original contact closure observer is not callable")
            ctx.observe_contact_closure()
        end
        local closure=ctx.contact_closed_observation
        assert(type(closure)=="table" and closure.Owner==ctx.launch_record and closure.Selection==selection and
            closure.Opening==opening and data.is_object(closure.Inputs) and data.is_object(closure.Lifetime) and
            data.is_object(closure.SharedScope) and text(closure.CaptureRef),
            "independent original contact closure/lifetime/scope sources unavailable")
        local closed={CaptureRef=closure.CaptureRef,Authority={Path=o.records.Host.authority,Sha256=o.records.Host.sourceSha256},Script=script,
            Lifetime=closure.Lifetime,SharedScope=closure.SharedScope,Inputs=closure.Inputs}
        for _,role in ipairs({"A","B"}) do
            local r=o.records[role];closed[role]={Registration=(role=="A" and a or b).Registration,
                Log={Path=r.stdout,Sha256=r.stdoutSha256},Capture={Path=r.capture,Sha256=r.sourceSha256}}
        end
        local observed=sources.contact_originals(data,selection,anchor,opening,closed)
        assert(observed.GuestVerdict=="Missing-Daybreak","public comparison cannot assert guest-denial proof")
        closed_ref=publish("contact-closed-original.json",closed);o.provider.contactOriginals=closed_ref;o.provider.outcomes=observed;return true
    end
    function hooks.closed(source)
        unchanged();assert(closed_ref,"original contact closure unavailable")
        source.contact=closed_ref;source.LifetimeReview=json.purenull;source.SharedScopeReview=json.purenull
        return source
    end
    return hooks
end