-- Independent review input for an annotated, already completed ordinary Full.
-- The execution plan (including any split) is verified by session.display.
local function keys(data,value,names,label)
    assert(data.is_object(value),"missing "..label)
    local count=0
    for _ in pairs(value) do count=count+1 end
    for name in names:gmatch("%S+") do
        assert(value[name]~=nil,"missing "..label.." "..name)
        count=count-1
    end
    assert(count==0,"unexpected field in "..label)
end

local function equal(v,x,y)
    if x==y then return true end
    if type(x)~="table" or type(y)~="table" or x==v.null or y==v.null or
        v.data.is_array(x)~=v.data.is_array(y) then return false end
    for k,value in pairs(x) do if not equal(v,value,y[k]) then return false end end
    for k in pairs(y) do if x[k]==nil then return false end end
    return true
end

local appFields="Request RequestSha256 ScenarioSha256 AuthorityHeader Event"
local function expected(v,dir,review)
    local data=v.data
    local oracleFile=path.join(dir,"compare/checkpoints.json")
    local oraclePin=data.read(path.join(dir,"plan/pins.json")).OracleDigest
    local raw=v.src.read(oracleFile,oraclePin:upper())
    local oracle=data.decode(raw,"Full checkpoints")
    assert(data.is_object(review) and review.Scope=="windows-live" and data.is_array(review.Samples)
        and #review.Samples==25 and #oracle==25,"missing reviewed Full checkpoints")
    local total=0
    for i,sample in ipairs(oracle) do
        local actual=review.Samples[i]
        assert(data.is_object(actual) and data.is_array(actual.To),"missing reviewed recipient list")
        for _,key in ipairs({"Id","To","Owner","Motion","Begins","Baseline","HidePosition","HideContact"}) do
            assert(equal(v,sample[key],actual[key]),"reviewed checkpoint differs "..sample.Id.." "..key)
        end
        assert(actual.Xmm==nil or actual.Xmm==sample.Xmm,"wrong reviewed position "..sample.Id)
        total=total+#actual.To
    end
    assert(total==44,"wrong reviewed recipient count")
end

local function schedule(v,original,actual)
    local t=v.anchor
    local names={"movement-denied","position-hidden","contact-hidden","grants-restored"}
    local offsets={1214,1294,1376,1469}
    local steps={"HidePosition","HideContact","Restore"}
    local wake,fence={1240,1320,1400},{1280,1360,1440}
    local signals,positions={},{}
    for _,name in ipairs(names) do signals[name]=true end
    assert(original.SchemaVersion==1 and original.Subject=="experiences/movement/multiplayer" and
        original.Experience=="movement" and v.data.is_array(original.Steps) and #original.Steps==46 and
        original.Steps[1].Action=="Start" and original.Steps[1].Role=="Host" and
        original.Steps[2].Action=="Wait" and original.Steps[2].Role=="Host" and
        original.Steps[2].Signal=="host-ready","incomplete original Full movement plan")
    for i,entry in ipairs(original.Steps) do
        if entry.Action=="Wait" and signals[entry.Signal] then table.insert(positions,i) end
    end
    assert(#positions==4,"missing or duplicate Full viewer checkpoint")
    local requests=v.data.array()
    for i,name in ipairs(names) do
        local at=positions[i]
        local wait,signal=original.Steps[at],original.Signals[name]
        assert(wait.Role=="Host" and wait.Signal==name and signal.Kind=="ConfirmedTick" and
            signal.SourceRole=="Host" and signal.Tick==t+offsets[i],"wrong original checkpoint "..name)
        if i<=3 then
            local r=original.Steps[at+1]
            assert(positions[i+1]==at+2 and r.Role=="Host" and r.Action=="Control" and
                r.Control==names[i+1] and r.BeforeTick==t+fence[i],"wrong original viewer fence")
            requests[i]={Step=steps[i],PriorTick=signal.Tick,WakeTick=t+wake[i],
                BeforeTick=r.BeforeTick,SampleTick=t+offsets[i+1]}
        end
    end
    assert(equal(v,actual,{SchemaVersion=1,AnchorTick=t,Requests=requests}),"wrong Full viewer schedule")
    return requests
end

function open(v,ctx,flags,dir)
    local s,data,src=v.state,v.data,v.src
    local l,r,plan=s.launcher,s.receipt,s.plan
    local file,pin=flags["full-display-review-input"],flags["full-display-review-input-sha256"]
    assert(ctx.command=="live-normalize" and file and pin and not flags["review-input"] and
        not flags["review-input-sha256"] and l.mode=="Full" and r.mode=="Full" and
        l.trialHandoff==nil and r.trialHandoff==nil and data.is_object(plan.FullDisplay),
        "missing independent ordinary Full review intake")
    local reviewFile=path.absolute(file,ctx.root)
    local raw,digest=src.read(reviewFile,pin:upper())
    local envelope=(s.decode or data.decode)(raw,"independent Full viewer review")
    keys(data,envelope,"Plan Application","review envelope")
    local app,review=envelope.Application,envelope.Plan
    keys(data,app,appFields,"reviewed Full application")
    assert(src.pin(app.RequestSha256) and src.pin(app.ScenarioSha256) and data.is_object(app.Request)
        and data.is_object(app.AuthorityHeader) and data.is_object(app.Event),"incomplete Full application")
    local split=plan.D29Exercise~=nil
    keys(data,review,"PlanSha256 OriginalPlan Expected AnchorSourceTick AnchorLeadTicks"..
        (split and " ControlExercise" or ""),"reviewed Full plan")
    assert(src.pin(review.PlanSha256) and review.PlanSha256==s.pins.Plan and
        l.materializedPlanSha256==review.PlanSha256 and r.materializedPlanSha256==review.PlanSha256 and
        r.launcherSha256==s.pins.Launcher,"independent Full plan or launcher pin differs")
    local original=review.OriginalPlan
    assert(data.is_object(original) and original.FullDisplay==nil and original.D29Exercise==nil and
        original.AnchorTick==v.anchor and plan.AnchorTick==v.anchor and review.AnchorSourceTick==l.anchorSourceTick
        and review.AnchorLeadTicks==2700 and l.anchorLeadTicks==2700 and
        src.positive(l.anchorSourceTick) and v.anchor-l.anchorSourceTick==2700,"wrong reviewed original or base")
    if split then
        local startup,closed=l.d29StartupBinding,l.fullDisplayApplication
        keys(data,closed,appFields,"closed Full application")
        assert(plan.D29Exercise=="FullDisplay" and review.ControlExercise=="FullDisplay" and
            startup.Case=="FullDisplay" and startup.NativeCaseExpected=="D29Display" and startup.ClaimsOnly==true
            and startup.Run==v.session and startup.Session==v.session and startup.HostProcess==v.host and
            startup.ScenarioSha256:upper()==app.ScenarioSha256 and closed.RequestSha256:upper()==app.RequestSha256
            and closed.ScenarioSha256:upper()==app.ScenarioSha256,"wrong selected Full startup or closure")
        local full=import("plan.full",{rootdir=dir,anonymous=true})
        full.verify_closed(ctx,s,original,src)
        if plan.Mode=="Full" then
            full.read_closed_application(s,app,assert(l.fullDisplayApplicationPins,
                "Missing original Full application source pins"))
        end
        for _,key in ipairs({"Request","Event","AuthorityHeader"}) do
            assert(equal(v,closed[key],app[key]),"closed Full application differs in "..key)
        end
    else
        assert(l.d29StartupBinding==nil,"unexpected split binding for legacy Full")
        -- Legacy execution adds the schedule alone. The split case is rebuilt
        -- and compared with its 44-step projection in session.display.
        local plain={}
        for key,value in pairs(plan) do
            if key~="FullDisplay" then plain[key]=value end
        end
        assert(equal(v,plain,original),"legacy Full execution differs from the reviewed original")
    end
    expected(v,dir,review.Expected)
    v.requests=schedule(v,original,plan.FullDisplay)
    v.app=app
    s.files[reviewFile]=digest
    v.recheck=function()
        assert(not os.islink(reviewFile) and hash.sha256(reviewFile):upper()==digest,"Full review input changed")
        for _,key in ipairs({"Launcher","Receipt","Plan"}) do
            assert(src.pin(s.pins[key]) and not os.islink(s.paths[key]) and hash.sha256(s.paths[key]):upper()==s.pins[key],
                "changed original Full "..key)
        end
    end
end

function settings(v)
    local b,base,app=v.roles.B,v.base,v.app
    local triggers,fences=v.data.array(),v.data.array()
    for i,r in ipairs(v.requests) do triggers[i],fences[i]=r.WakeTick,r.BeforeTick end
    local settings={run=v.sessionText,session=v.sessionText,host=v.host,viewer_b=b.Player,anchor=v.anchor,
        fences=fences,trigger_ticks=triggers}
    local wanted={schemaVersion=1,mode="Full",scenarioSha256=app.ScenarioSha256,expected=settings,
        admission={sequence=b.AdmissionSequence,tick=b.AdmissionTick,player=b.Player,peer=b.Peer,epoch=b.Epoch},
        anchorSource={sequence=base.sequence,tick=base.tick},anchorLeadTicks=2700}
    assert(base.sequence<b.AdmissionSequence and equal(v,app.Request,wanted),
        "reviewed request differs from original B admission or base")
    local header,event,row=app.AuthorityHeader,app.Event,v.settings
    assert(header.kind=="authorityCapture" and header.schemaVersion==1 and header.runId==v.session and
        header.sessionId==v.session and header.process==v.host,"foreign Full application header")
    assert(event.kind=="fullDisplaySettingsApplication" and event.requestSha256==app.RequestSha256 and
        event.scenarioSha256==app.ScenarioSha256 and event.status=="accepted" and
        event.admissionSequence==b.AdmissionSequence and event.anchorSourceSequence==base.sequence and
        equal(v,event.accepted,settings),"missing independent native Full settings acceptance")
    assert(row and row.result=="accepted" and row.reason==nil and row.sequence==event.sequence and
        v.src.positive(row.tick) and row.tick==event.tick and row.tick>=b.BaselineTick and row.tick<triggers[1] and
        row.sequence>b.BaselinePublication and row.sequence<v.decisions[1].sequence and row.sequence<v.applied[1].sequence and
        row.admissionSequence==event.admissionSequence and row.anchorSourceSequence==event.anchorSourceSequence and
        row.sourceSha256:upper()==event.requestSha256 and row.scenarioSha256:upper()==event.scenarioSha256 and
        row.viewer==b.Player and row.anchorTick==v.anchor and row.bPeer==b.Peer and row.bEpoch==b.Epoch and
        equal(v,row.fences,fences) and equal(v,row.triggerTicks,triggers),"persisted native Full settings differ")
    return {Native=row,Event=event,Accepted=event.accepted}
end
