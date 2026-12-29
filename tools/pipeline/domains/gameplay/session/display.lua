local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- D29 binds the original Full plan, even when movement resumed earlier
-- in a smaller, independently selected per-viewer execution plan.
local max_tick=9007199254740991
local function tick(n) return type(n)=="number" and n%1==0 and n>0 and n<=max_tick end
local function positive(n) return identity.wide(n) or tick(n) end

function bind(original,execution,records,launcher,journal,materializer,map)
    if #original.Steps~=46 or original.FullDisplay~=nil or original.D29Exercise~=nil or
        #original.ProtectedControls~=10 then return "complete unannotated Full movement plan" end
    local anchor=launcher.anchorTick
    if not tick(anchor) or anchor>max_tick-1469 or not tick(launcher.anchorSourceTick) or not tick(launcher.anchorLeadTicks) or
        launcher.anchorLeadTicks<2700 or anchor-launcher.anchorSourceTick~=launcher.anchorLeadTicks or
        original.AnchorTick~=anchor or execution.AnchorTick~=anchor then return "D29 anchor differs" end
    local schedule={SchemaVersion=1,AnchorTick=anchor,Requests={}}
    local ticks={1214,1294,1376,1469}
    for i,f in ipairs(map.DisplayFences) do
        local prior,sample=original.Signals[f.Prior].Tick,original.Signals[f.Sample].Tick
        local wake,before=anchor+f.Wake,anchor+f.Before
        if prior~=anchor+ticks[i] or sample~=anchor+ticks[i+1] or
            not (prior<wake and wake<before and before<sample) then return "D29 signal differs" end
        table.insert(schedule.Requests,{Step=f.Step,PriorTick=prior,SampleTick=sample,WakeTick=wake,BeforeTick=before})
    end
    local projection=materializer.projection(original,schedule,map,anchor,"FullDisplay")
    if #execution.Steps~=44 or #execution.ProtectedControls~=8 or not execution.FullDisplay or
        not materializer.same(projection,execution) then return "missing display projection" end
    local h,rows,f=journal.header,journal.rows,journal.footer
    if h.kind~="authorityCapture" or h.schemaVersion~=1 or h.runId~=launcher.sessionId or
        h.sessionId~=launcher.sessionId or h.process~=records.Host.identity or not positive(h.process) or
        f.attempted~=#rows or f.written~=#rows or f.droppedRecords~=0 then return "D29 journal differs" end
    local source,settings
    for i,r in ipairs(rows) do
        if r.sequence~=i then return "D29 journal sequence" end
        if r.kind=="laneCommit" and r.tick==launcher.anchorSourceTick then
            if source or r.snapshotStatus~="observed" or not positive(r.snapshot.bodyId) then return "D29 base commit" end
            source=i
        elseif r.kind=="viewerDisplaySettings" then
            if settings then return "D29 repeated settings" end
            settings=i
        end
    end
    if not source or not settings or source>=settings then return "D29 base commit" end
    for _,role in ipairs({"A","B"}) do
        local r=records[role]
        if not r or not positive(r.identity) or r.role~=role or r.attempt~=1 then return role.." original process" end
    end
    local a,b=records.A.identity,records.B.identity
    if a==b or a==h.process or b==h.process then return "D29 original process alias" end
    return "pass",rows[source],rows[settings]
end

function restore(ctx,flags,state,src,trace,dir)
    local pathToReview=path.absolute(flags["full-display-review-input"],ctx.root)
    local raw=src.read(pathToReview,flags["full-display-review-input-sha256"]:upper())
    local plan=state.data.decode(raw,"reviewed split display").Plan
    local materializer=import("plan.materialize",{rootdir=dir,anonymous=true})
    local controls,anchor=trace.nativeControls,state.launcher.anchorTick
    local map=state.data.read(path.join(dir,"plan/display.json"))
    assert(plan.ControlExercise=="FullDisplay" and plan.PlanSha256==state.pins.Plan and
        plan.AnchorSourceTick==state.launcher.anchorSourceTick and plan.AnchorLeadTicks==state.launcher.anchorLeadTicks)
    local result,base,settings=bind(plan.OriginalPlan,state.plan,state.records,state.launcher,state.journal,materializer,map)
    assert(result=="pass",result)
    local target=anchor+1280
    local restored,motion
    assert(#trace.authority==25 and #trace.recipients==44)
    for _,r in ipairs(controls) do
        assert(r.control~="position-hidden" and r.control~="contact-hidden","mixed D29 exercises")
        if r.control=="grants-restored" then assert(not restored); restored=r end
    end
    assert(restored and restored.scope=="nativeHostOperation" and restored.receiptOrdinal==3 and
        restored.hostProcess==state.records.Host.identity and src.pin(restored.receiptSha256) and
        tick(restored.armedTick) and restored.armedTick>anchor+1214 and restored.armedTick<target,"missing split Full movement restoration")
    for _,row in ipairs(trace.appliedLaneInputs) do
        if row.tick==target then assert(not motion,"duplicate restoration effect"); motion=row end
    end
    local b=state.clients.B.binding
    assert(settings.result=="accepted" and settings.viewer==b.player and settings.bPeer==b.peer and
        settings.bEpoch==b.epoch and settings.anchorTick==anchor and settings.anchorSourceSequence==base.sequence and
        tick(settings.tick) and settings.tick<anchor+1240,"restoration differs from the original display settings")
    local body=base.snapshot.bodyId
    local commit=state.journal.commits[target]
    local prior=state.journal.commits[target-1]
    assert(trace.bodyId==identity.decimal(body) and motion and state.journal.rows[motion.sequence]==motion and
        motion.bodyId==body and commit and prior and commit.sequence==motion.commitRef and
        prior.snapshot.bodyId==body and commit.snapshot.bodyId==body,
        "restoration effect differs from the selected original display body")
    assert(motion.peer==b.peer and motion.epoch==b.epoch and motion.player==b.player and
        motion.action=="right" and motion.beforeXMm==-90 and motion.afterXMm==-80,"missing original B motion after restoration")
    return {ControlReceiptOrdinal=restored.receiptOrdinal,ControlReceiptSha256=restored.receiptSha256,
        ArmedTick=restored.armedTick,AppliedTick=target,AppliedSequence=motion.sequence,
        CommitSequence=motion.commitRef,CollectedSequence=motion.collectedRef}
end
