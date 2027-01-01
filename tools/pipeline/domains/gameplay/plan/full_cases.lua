-- Offline public data only. The writer here emits authored scripts and a
-- projection into this case's directory. It does not collect a live receipt.
local pcall=import("lib.lua.pcall",{anonymous=true})
local function rejects(fn,reason)
    local ok,err=pcall(fn)
    assert(not ok and tostring(err):find(reason,1,true),"missing D29 refusal for "..reason)
end

local function application_case(dir,m)
    local project=import("viewer_application",{rootdir=path.join(dir,"../session"),anonymous=true}).project
    local f=import("settings",{rootdir=dir,anonymous=true}).fixture(true)
    local app=f.envelope.Application
    local wire={schema=1,mode="Full",scenario_sha256=f.scenario,expected=app.Request.expected,
        admission=app.Request.admission,anchor_source=app.Request.anchorSource,anchor_lead_ticks=2700}
    local result={identity={role="authority",run_id=9,session_id=9,process=100},sequence=6,tick=3751,
        source_sha256=app.RequestSha256,scenario_sha256=f.scenario,outcome={kind="Ok",accepted=app.Event.accepted}}
    local function inspect()
        return project(wire,app.RequestSha256,result,f.journal.Header,f.journal.Rows[6])
    end
    assert(m.same(inspect(),app))
    result.outcome.kind="Err"
    rejects(inspect,"missing actual native display acceptance")
    result.outcome.kind="Ok"
    local native=f.journal.Rows[6]
    for _,key in ipairs({"viewer","anchorTick","bPeer","bEpoch","triggerTicks","fences"}) do
        local saved=native[key]
        native[key]=type(saved)=="table" and {} or saved+1
        rejects(inspect,"display journal settings differ from native return")
        native[key]=saved
    end
    result.sequence=7
    rejects(inspect,"display return differs from original journal occurrence")
end

local function authority_transition_case(dir,request)
    local verify=import("viewer",{rootdir=path.join(dir,"../session"),anonymous=true}).verify_authority_transition
    local wake,target=request.WakeTick,request.WakeTick+1
    local function lane(tick,sequence)
        return {kind="laneCommit",tick=tick,sequence=sequence,snapshotStatus="observed",snapshot={bodyId=17}}
    end
    local wake_row,application_row=lane(wake,3),lane(target,6)
    local prior=lane(request.PriorTick,2)
    local decision={kind="viewerDisplayScheduled",step="hidePosition",player=23,admissionSequence=1,
        anchorTick=4000,stagedAfterTick=wake,targetTick=target,sequence=4}
    local application={kind="viewerDisplay",step="hidePosition",player=23,anchorTick=4000,
        targetTick=target,outcome="applied",tick=target,sequence=5}
    local state={body=17,anchor=4000,roles={A={Peer=31},B={Peer=32,Player=23,AdmissionSequence=1}},
        state={journal={commits={[wake]=wake_row,[target]=application_row},rows={wake_row,decision,application,application_row}}}}
    local function inspect() verify(state,request,prior,1,decision,application) end
    inspect()
    for _,row in ipairs({wake_row,application_row}) do
        row.snapshot.bodyId=18
        rejects(inspect,"unobserved or foreign viewer commit")
        row.snapshot.bodyId=17
    end
    decision.kind="viewerDisplay"
    rejects(inspect,"wrong original decision or committed wake")
    decision.kind="viewerDisplayScheduled"
    application.kind="viewerDisplayScheduled"
    rejects(inspect,"viewer transition missed or out of order")
    application.kind="viewerDisplay"
    application.tick=target+1
    rejects(inspect,"viewer transition missed or out of order")
    application.tick=target
    inspect()
end

function check(ctx,dir,m,stock,receipt,spec,work,frozen,projection)
    local adapter=import("full",{rootdir=dir,anonymous=true})
    local src=import("sources",{rootdir=path.join(dir,"../session"),anonymous=true})
    local localctx={root=ctx.root,work_dir=work,cancelled=ctx.cancelled}
    local split=spec.exercise=="FullDisplay"
    local scenario=path.join(dir,"stock.json")
    local sha=frozen.StockDigest:upper()
    local hook=receipt.Pins.HookSha256
    local review={SchemaVersion=1,Case=spec.exercise,ScenarioSha256=sha,MapSha256=frozen.LegacyMapSha256,
        SourceSha256=string.rep("F",64),HookSha256=hook,ReviewRef="offline-selection"}
    local pins={ScenarioSha256=sha,SourceSha256=review.SourceSha256,HookSha256=hook,D29StartupSelection=review}
    local input={mode="Full",scenario=scenario,pins=pins,
        verify=function() assert(hash.sha256(scenario):upper()==sha) end}
    local flags=split and {["ordinary-full-fixture-sha256"]=sha} or {}
    local display={Mode="Full",ScenarioSha256=sha,Run=9,Session=9,HostProcess=100}
    local function prepare() return adapter.prepare(localctx,input,flags) end
    input.d29,input.display=prepare()
    local binding=adapter.bind(input.d29,9,split and display or nil)
    assert(binding.ClaimsOnly==true and binding.Case==spec.exercise and binding.ReviewRef==review.ReviewRef and
        binding.NativeCaseExpected==(split and "D29Display" or "AddonDenial"))
    if spec.probe=="binding" then
        pins.D29StartupSelection=nil
        rejects(prepare,"missing reviewed D29 selection")
        pins.D29StartupSelection=review
        review.MapSha256=frozen.DisplayDigest:upper()
        rejects(prepare,"Full scenario, map or hook differs")
        review.MapSha256=frozen.LegacyMapSha256
        pins.ConnectionHooksSha256=string.rep("7",64)
        rejects(prepare,"Full scenario, map or hook differs")
        pins.ConnectionHooksSha256=nil
        flags["ordinary-full-fixture-sha256"]=not split and sha or nil
        rejects(prepare,"original D29 selection and explicit startup differ")
        if split then
            application_case(dir,m)
            authority_transition_case(dir,projection.FullDisplay.Requests[1])
            display.Session=10
            rejects(function() adapter.bind(input.d29,9,display) end,"independent display startup differs")
        else
            rejects(function() adapter.bind(input.d29,9,display) end,"global denial cannot carry display startup")
        end
        return
    end
    assert(spec.probe=="projection")
    -- Exercise the public data contract with this case's own fixture bytes.
    -- No protected provider is loaded or credited by an offline selection.
    local _,selected,refs=adapter.recipe(work,stock,input.display,spec.exercise,spec.anchor,1300)
    local folder=path.join(work,"scenario-inputs")
    assert(not os.exists(folder) and not os.islink(folder))
    os.mkdir(folder)
    for key,ref in pairs(refs) do
        local source=path.join(work,ref.Role..".txt")
        assert(not ctx.cancelled() and not os.islink(source) and hash.sha256(source):upper()==projection.Scripts[key].Sha256
            and not os.exists(ref.Path) and not os.islink(ref.Path),"wrong case-local authored script")
        io.writefile(ref.Path,io.readfile(source,{encoding="binary"}),{encoding="binary"})
    end
    assert(#selected.Steps==#projection.Steps and m.same(selected.ProtectedControls,projection.ProtectedControls)
        and m.same(selected.FullDisplay,projection.FullDisplay),"selected fixture differs from original projection")
    for i,row in ipairs(projection.Steps) do
        local actual=selected.Steps[i]
        for k,value in pairs(row) do
            if k=="Script" then
                assert(actual.Script==refs[row.Participant].Path and actual.ScriptSha256==row.ScriptSha256)
            else assert(m.same(actual[k],value),"selected fixture step differs at "..i.."/"..k) end
        end
    end
    local file=path.join(work,"materialized-plan.json")
    import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true}).write(file,selected)
    local out=adapter.handoff(localctx,input,flags,binding,file)
    local part=split and out.Plan or out.Denial
    assert(out.Case==spec.exercise and part.PlanSha256==hash.sha256(file):upper() and
        #selected.Steps==spec.steps and #part.OriginalPlan.Steps==46 and
        m.same(selected.OriginalSteps,part.OriginalPlan.Steps))
    if split then
        local count=0
        for _ in pairs(part) do count=count+1 end
        assert(count==6 and part.ControlExercise==spec.exercise and part.AnchorLeadTicks==2700 and
            part.AnchorSourceTick==1300 and #part.Expected.Samples==25 and not out.Denial)
    else
        assert(not out.Plan and part.Subject=="addon-read-denial" and part.ReviewRef==review.ReviewRef and
            out.DenialBeginOffset==1361 and out.DenialAcknowledgementDeadlineOffset==1376)
    end
    local state={plan=selected,paths={Plan=file},files={},launcher={d29StartupBinding=binding,
        anchorSourceTick=1300,anchorLeadTicks=2700}}
    adapter.verify_closed(localctx,state,part.OriginalPlan,src)
    for _,key in ipairs({"A:1","B:1","B:2"}) do
        local ref=out.ScriptReferences[key]
        assert(ref.Path==selected.Scripts[key].Path and state.files[ref.Path]==ref.Sha256)
    end
    -- The closed reader must reject the other exercise even with intact scripts.
    selected.D29Exercise=split and "AddonDenial" or "FullDisplay"
    rejects(function() adapter.verify_closed(localctx,state,part.OriginalPlan,src) end,
        "unreviewed D29 case")
    selected.D29Exercise=spec.exercise
    selected.OriginalSteps[1].Role="B"
    rejects(function() adapter.verify_closed(localctx,state,part.OriginalPlan,src) end,
        "original Full plan differs from authored exercise")
end
