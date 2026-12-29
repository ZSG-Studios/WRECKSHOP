-- Separate supervised ContactDenial. Allocation is never assigned-slot or scope proof.
local pcall=import("lib.lua.pcall",{anonymous=true})
local json=import("core.base.json",{anonymous=true})
local function text(v) return type(v)=="string" and v:match("%S") and #v<=512 end
local function pin(v) return type(v)=="string" and #v==64 and v:match("^[0-9A-F]+$") end
local function positive(v) return type(v)=="number" and v>0 and v%1==0 and v<=9007199254740991 end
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
    assert(type(scope)=="table" and scope.Owner==ctx.launch_record and scope.Platform=="Windows" and scope.Clock=="QPC" and
        positive(scope.Token) and text(scope.ObservationRef) and text(scope.DomainRef) and
        scope.ObservationRef~=review.StartupRef and scope.ObservationRef~=review.SlotReviewRef,
        "original separate supervisor scope observation unavailable before Prepare")
    local hooks={scope="windows-live-contact-denial"}
    local o,selection,anchor,scenario,script,opening,opening_ref,first_ref,closed_ref
    local retained_sources={}
    local function bytes_file(file,raw)
        assert(not os.exists(file) and not os.islink(file),"preserving original ContactDenial source")
        local f=assert(io.open(file,"wb"));local ok=pcall(function() f:write(raw) end)
        local done,result=pcall(f.close,f);assert(ok and done and result==true,"ContactDenial original writer did not close")
        local ref={Path=file,Sha256=hash.sha256(file):upper()};table.insert(retained_sources,ref);return ref
    end
    local function publish(leaf,value)
        local file=path.join(ctx.work_dir,leaf);assert(not os.exists(file),"preserving original ContactDenial observation")
        data.write(file,value);local ref={Path=file,Sha256=hash.sha256(file):upper()};table.insert(retained_sources,ref);return ref
    end
    local function unchanged()
        input.verify()
        assert(ctx.contact_scope_observation==scope and scope.Owner==ctx.launch_record and
            scope.Token==selection.WindowsInstance and scope.DomainRef==selection.QpcDomainRef,
            "original ContactDenial scope source replaced")
        for _,ref in ipairs(retained_sources) do assert(hash.sha256(ref.Path):upper()==ref.Sha256,"original ContactDenial retained source changed") end
    end
    function hooks.initialize(owner)
        o=owner;assert(o.obs.data==data,"ContactDenial source codec substituted")
        selection={Mode="ContactDenial",Addon="movement-rust",RunId=o.label,Run=o.run,Session=o.run,
            HostProcess=o.captures.Host,PlayerA=review.PlayerA,PlayerB=review.PlayerB,VectorSha256=review.VectorSha256,
            StartupRef=review.StartupRef,OwnerReleaseRef=review.OwnerReleaseRef,SlotReviewRef=review.SlotReviewRef,
            WindowsInstance=scope.Token,QpcDomainRef=scope.DomainRef}
        o.selection=selection;ctx.daybreak_contact_original={Owner=ctx.launch_record,Selection=selection,Scope=scope}
        o.provider.plan={SchemaVersion=1,Mode=input.mode,Subject=o.stock.Subject,Experience="movement",Signals={},Steps={},Scripts={},
            ProtectedControls={},Expected={},BeforeB="contact-a-owned"}
    end
    local function guard() o.budget();assert(scope==ctx.contact_scope_observation and scope.Owner==ctx.launch_record and scope.Token==selection.WindowsInstance and scope.DomainRef==selection.QpcDomainRef,"original scope source replaced") end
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
            string.format("%.0f",scope.Token),tostring(hostpid),review.VectorSha256,sha},"|")
        if role=="A" then
            assert(request.launched and request.launched.Script==script.Path and request.launched.ScriptSha256==script.Sha256,
                "original contact A script substituted")
        elseif role=="B" then assert(not request.launched.Script,"passive contact B has a script") end
    end
    function hooks.barrier(name,r,ops)
        if name=="host-ready" then
            assert(r.role=="Host" and not first_ref,"repeated contact Host barrier")
            local row=await(ops,function()
                if not r.online then return end
                local selected=o.obs.commits[r.latest_tick];if selected and selected.tick>0 then return selected end
            end,"original contact Host lane observation unavailable")
            anchor={RunId=o.label,Run=o.run,Session=o.run,HostProcess=r.identity,ObservedTick=row.tick,
                AnchorTick=row.tick+300,HostObservationRef=row.originalRef}
            local why;scenario,why=plan.caller(selection,anchor);assert(scenario,why)
            o.scenario=scenario
            script=bytes_file(path.join(ctx.work_dir,scenario.Plan.ClientA.FileName),scenario.Plan.ClientA.Bytes)
            local p=o.provider.plan;p.AnchorTick=anchor.AnchorTick;p.AnchorSourceTick=row.tick;p.AnchorLeadTicks=300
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
                    assert(not r.baselineEpoch or r.baselineEpoch==row.epoch,"contact baseline rebound")
                    r.baselineEpoch=row.epoch;return row
                end
            end
        end,"original contact baseline unavailable")
    end
    function hooks.execute(ops)
        ops.start("Host",1);ops.barrier("Host","host-ready")
        ops.start("A",1);ops.barrier("A","contact-a-owned");ops.start("B",1)
        baseline("A",ops);baseline("B",ops)
        await(ops,function() return o.records.Host.latest_tick>=scenario.Plan.FinalAuthorityTick and o.obs.commits[scenario.Plan.FinalAuthorityTick] end,
            "original contact final authority observation unavailable")
        -- Actual assigned B remains independent; never take slot from its role.
        await(ops,function() return originals.read(o,"B",false) end,"original passive B assignment unavailable")
        ops.stop("B","Clean");ops.stop("A","Clean");ops.stop("Host","Clean");return true
    end
    function hooks.complete(rows)
        unchanged();assert(rows.Host and rows.A and rows.B and rows.Host.code==0 and rows.A.code==0 and rows.B.code==0,
            "original contact roles did not close cleanly")
        local a,b=originals.read(o,"A",true),originals.read(o,"B",true)
        assert(a and b and opening,"original contact closed registrations unavailable")
        -- Independent closed reviews are acquired only after actual closure. No
        -- callback or requested selection supplies its own accepted review.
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