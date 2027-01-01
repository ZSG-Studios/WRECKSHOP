-- Offline: the ContactDenial start-up lead, its wait and the reader's exact
-- check (WS-106). The clock is fake and no process is started.
local pcall=import("lib.lua.pcall",{anonymous=true})

-- One Host tick per 1/60 s unless `stalled`. Returns the outcome and the time waited.
local function wait(startup,from,options)
    options=options or {}
    local host,now={latest_tick=from},1000
    local ok,problem=pcall(startup.await_anchor,host,{AnchorTick=4522,TickRateHz=60},
        function() assert(not options.exit_at or now<options.exit_at,"client exited") end,
        function() return now end,
        function(ms)
            assert(ms>0);now=now+ms
            if not options.stalled then host.latest_tick=from+math.floor((now-1000)*60/1000) end
        end,options.deadline or 1000000)
    return ok,tostring(problem),now-1000
end

-- The real producer, from its Host barrier to the wait for the anchor.
local function produced(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local vector=import("tools.pipeline.domains.gameplay.contact.plan",opt).vector().originalSha256
    local pinned=string.rep("A",64)
    local record={}
    local current={root=ctx.root,work_dir=work,host="windows",launch_record=record,
        contact_scope_observation={Owner=record,Platform="Windows",Clock="QPC",Token=5,
            ObservationRef="unit-observation",DomainRef="unit-domain"}}
    local input={mode="ContactDenial",frame_control_requested=false,contact={fixture=vector},verify=function() end,
        pins={SourceSha256=pinned,HookSha256=pinned,ContactDenialSetupReview={SchemaVersion=1,
            Kind="ReviewedOriginalGameSetup",VectorSha256=vector,SourceSha256=pinned,HookSha256=pinned,
            PlayerA=1,PlayerB=2,StartupRef="unit-startup",OwnerReleaseRef="unit-release",SlotReviewRef="unit-slots"}}}
    -- The deadline has passed, so each wait returns what it already has or refuses.
    local hooks=import("tools.pipeline.domains.daybreak.contact_startup",opt).prepare_contact(current,input,
        {["contact-denial-fixture-sha256"]=vector},os.mclock(),data)
    local source={tick=22,originalRef="authority:23"}
    local owner={label="contact-unit",run=7,captures={Host=8,A=9,B=10},stock={Subject="experiences/movement/multiplayer"},
        phases={},provider={},budget=function() end,scan=function() end,
        records={Host={role="Host",attempt=1,pid=1,native_capture="unit",identity=8,online=true,latest_tick=22},A={},B={}},
        obs={data=data,commits={[22]=source},client_rows=function() return {{baseline=true,tick=40,epoch=1}} end}}
    hooks.initialize(owner)
    local ops={start=function() end,check=function() end,stop=function() raise("stopped before the anchor") end}
    ops.barrier=function(role,name)
        if name=="host-ready" then hooks.barrier(name,owner.records[role],ops) end
    end
    local ok,problem=pcall(hooks.execute,ops)
    return owner.provider.plan,ok,tostring(problem)
end

function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local startup=import("tools.pipeline.domains.daybreak.contact_startup",opt)
    local reader=import("tools.pipeline.domains.gameplay.contact.normalize",opt)
    local work=path.join(ctx.root,".data/tmp/daybreak-unit-"..hash.uuid4():gsub("-",""))
    os.mkdir(work)

    local plan,ok,problem=produced(ctx,work)
    assert(plan.AnchorSourceTick==22 and plan.AnchorLeadTicks==4500 and plan.AnchorTick==4522 and plan.FinalTick==4632,
        "contact plan does not carry the start-up lead")
    assert(not ok and problem:find("original contact Host did not reach its anchor",1,true),
        "contact encounter did not wait for its anchor: "..problem)

    local function closed(lead,change)
        local p={AnchorTick=22+lead,AnchorSourceTick=22,AnchorLeadTicks=lead}
        local l={anchorTick=22+lead,anchorSourceTick=22,anchorLeadTicks=lead}
        if change then change(p,l) end
        return reader.anchored(p,l)
    end
    assert(reader.anchored(plan,{anchorTick=4522,anchorSourceTick=22,anchorLeadTicks=4500}),"produced contact lead was refused")
    for _,lead in ipairs({300,4499,4501}) do assert(not closed(lead),"accepted a contact lead of "..lead) end
    assert(not closed(4500,function(p) p.AnchorTick=4523 end) and not closed(4500,function(_,l) l.anchorTick=4523 end) and
        not closed(4500,function(p,l) p.AnchorTick,l.anchorTick=4523,4523 end) and
        not closed(4500,function(_,l) l.anchorSourceTick=23 end) and
        not closed(4500,function(_,l) l.anchorLeadTicks=300 end),"accepted contradictory contact anchors")

    -- 3,960 ticks left are 66 s, past the 30 s that the other waits use.
    local waited
    ok,problem,waited=wait(startup,562)
    assert(ok and waited>=66000 and waited<=66050,"wait for a fast start was "..waited.." ms: "..problem)
    ok,problem,waited=wait(startup,562,{stalled=true})
    assert(not ok and waited==96000 and problem:find("did not reach its anchor",1,true),"stalled Host waited "..waited.." ms")
    ok,problem,waited=wait(startup,562,{stalled=true,deadline=1100})
    assert(not ok and waited==100,"wait passed the session deadline")
    ok,problem,waited=wait(startup,4522)
    assert(ok and waited==0,"waited after the anchor")
    ok,problem=wait(startup,562,{exit_at=1200})
    assert(not ok and problem:find("client exited",1,true),"a client exit was hidden")
    os.rm(work)
    return true
end
