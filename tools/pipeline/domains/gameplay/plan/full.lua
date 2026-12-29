-- Public Full data only. Daybreak owns the authenticated selection, Host
-- allocation, native submission, controls and every observation of the run.
local json=import("core.base.json",{anonymous=true})
local bytes=import("core.base.bytes",{anonymous=true})
local dir=os.scriptdir()
local m=import("materialize",{rootdir=dir,anonymous=true})
local ids=import("identity",{rootdir=path.join(dir,"../session"),anonymous=true})
local scripts={["A:1"]="A",["B:1"]="B",["B:2"]="BClean"}
local actions={"addon-disabled","movement-denied","position-hidden","contact-hidden","grants-restored",
    "expired-generation","bad-second-command","bad-worker-reply","worker-interrupted","fresh-worker-control"}

local function pin(x)
    return type(x)=="string" and #x==64 and x:match("^[0-9A-F]+$") and x~=string.rep("0",64)
end
local function integer(n)
    return type(n)=="number" and n%1==0 and n>0 and n<=9007199254740991
end
local function shape(row,fields)
    if type(row)~="table" then return false end
    local allowed={}
    for k in fields:gmatch("%S+") do
        if row[k]==nil then return false end
        allowed[k]=true
    end
    for k in pairs(row) do if not allowed[k] then return false end end
    return true
end

-- Daybreak selects the authored map by its historical identity. Its JSON
-- projection has a separate byte pin. The launch scenario is the actual JSON.
local function reviewed_selection(r,pins,frozen)
    assert(shape(r,"SchemaVersion Case ScenarioSha256 MapSha256 SourceSha256 HookSha256 ReviewRef") and
        r.SchemaVersion==1 and (r.Case=="FullDisplay" or r.Case=="AddonDenial") and
        type(r.ReviewRef)=="string" and r.ReviewRef:match("%S") and #r.ReviewRef<=256,"missing reviewed D29 selection")
    for _,key in ipairs({"ScenarioSha256","SourceSha256","HookSha256"}) do
        assert(pin(r[key]) and r[key]==pins[key],"D29 reviewed input differs at "..key)
    end
    assert((pins.ConnectionHooksSha256==nil or pins.ConnectionHooksSha256==r.HookSha256) and
        r.ScenarioSha256==frozen.StockDigest:upper() and pin(r.MapSha256) and
        r.MapSha256==frozen.LegacyMapSha256,"Full scenario, map or hook differs")
end

function selection(input,flags,frozen)
    assert(input.mode=="Full" and not flags["contact-denial-fixture-sha256"],"expected an ordinary Full selection")
    local r=input.pins.D29StartupSelection
    reviewed_selection(r,input.pins,frozen)
    local explicit=flags["ordinary-full-fixture-sha256"]
    assert((r.Case=="FullDisplay" and explicit==r.ScenarioSha256) or
        (r.Case=="AddonDenial" and explicit==nil),"original D29 selection and explicit startup differ")
    return {Case=r.Case,ScenarioSha256=r.ScenarioSha256,SourceSha256=r.SourceSha256,
            MapSha256=r.MapSha256,HookSha256=r.HookSha256,ReviewRef=r.ReviewRef,ClaimsOnly=true}
end

-- The provider supplies the original verified five-field display selection
-- before any child starts. No native fields, admission or authority are issued.
function bind(review,run,display)
    assert(review.ClaimsOnly==true and (integer(run) or ids.wide(run)),"invalid launcher capture identity")
    local native,host="AddonDenial",json.purenull
    if review.Case=="FullDisplay" then
        assert(shape(display,"Mode ScenarioSha256 Run Session HostProcess") and display.Mode=="Full"
            and display.ScenarioSha256==review.ScenarioSha256 and display.Run==run and display.Session==run and
            (integer(display.HostProcess) or ids.wide(display.HostProcess)),"independent display startup differs")
        native,host="D29Display",display.HostProcess
    else
        assert(review.Case=="AddonDenial" and display==nil,"global denial cannot carry display startup")
    end
    return {Case=review.Case,NativeCaseExpected=native,ScenarioSha256=review.ScenarioSha256,
        Run=run,Session=run,HostProcess=host,ClaimsOnly=true,ReviewRef=review.ReviewRef}
end

local function controls(plan,anchor)
    local count=0
    for _,step in ipairs(plan.Steps) do
        if step.Action=="Control" then
            count=count+1
            assert(step.Role=="Host" and step.Provider=="Daybreak" and step.Control==actions[count] and
                step.BeforeTick==anchor+1040+80*count,"changed original Full operation or fence")
        end
    end
    assert(count==10 and #plan.Steps==46 and m.same(plan.ProtectedControls,actions),"incomplete original Full")
end

local function source_data(ctx,files)
    local data=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local src=import("sources",{rootdir=path.join(dir,"../session"),anonymous=true})
    local function read(name,digest)
        local file=path.absolute(path.join(dir,name))
        local raw,sha=src.read(file,digest and digest:upper())
        if files then
            assert(not files[file] or files[file]==sha,"changed original Full input")
            files[file]=sha
        end
        return data.decode(raw,file)
    end
    local pins=read("pins.json")
    local stock=read("stock.json",pins.StockDigest)
    local map=read("display.json",pins.DisplayDigest)
    local expected=read("../compare/checkpoints.json",pins.OracleDigest)
    assert(#stock.Samples==25 and #expected==25 and stock.TickRateHz==60 and stock.InputLeadTicks==6 and
        map.Subject=="per-player-display" and map.SeparateSubject=="addon-read-denial" and
        map.ResumeMovementBefore==1280 and #map.DisplayFences==3,"wrong original Full inventory")
    local delivered,begins=0,0
    for i,row in ipairs(expected) do
        begins=begins+row.Begins
        assert(stock.Samples[i].Id==row.Id and row.Xmm==stock.Samples[i].Xmm and
            stock.Samples[i].Hits==begins and stock.Samples[i].Owner==row.Owner)
        delivered=delivered+#row.To
    end
    assert(delivered==44 and begins==3)
    return stock,map,expected,pins,data
end

-- Capture the exact externally reviewed record. The live selector still
-- independently requires the display opt-in or explicit reviewed denial.
function capture_selection(ctx,flags,inputs,source)
    assert(not flags["trial-mode"] and not flags["contact-denial-fixture-sha256"] and
        path.absolute(flags["scenario-file"],ctx.root)==path.join(dir,"stock.json"),
        "Full review requires the original ordinary stock scenario")
    local _,_,_,frozen,data=source_data(ctx)
    local src=import("sources",{rootdir=path.join(dir,"../session"),anonymous=true})
    local file=path.absolute(flags["review-input"],ctx.root)
    local raw,sha=src.read(file,flags["review-input-sha256"]:upper(),false,4096)
    local review=data.decode(raw,file)
    reviewed_selection(review,{ScenarioSha256=inputs.ScenarioSha256,HookSha256=inputs.HookSha256,
        SourceSha256=source.SourceSha256},frozen)
    return review,sha
end

-- The protected provider remains the sole writer of scenario-inputs and
-- materialized-plan.json. This adapter never starts a role or issues a receipt.
local function prepared(ctx,input,flags)
    input.verify()
    assert(input.scenario==path.join(dir,"stock.json"),"Full requires the original stock scenario")
    local stock,map,expected,pins,data=source_data(ctx)
    return selection(input,flags,pins),map,stock,expected,data
end

function prepare(ctx,input,flags)
    local review,map=prepared(ctx,input,flags)
    return review,map
end

-- Reconstruct the unannotated provider plan from pinned public data alone.
-- The execution format retains the original rows and the sample lookup.
function recipe(root,stock,map,exercise,anchor,source)
    assert(integer(source) and integer(anchor) and anchor<=9007199254740991-4096 and anchor-source==2700,
        "missing observed Full anchor or wrong lead")
    local receipt={Pins={},ScratchDirectory=root,AnchorTick=anchor,Scripts={}}
    for key,role in pairs(scripts) do
        local raw=m.script(stock.Scripts[key],anchor)
        receipt.Scripts[key]={Path=path.join(root,"scenario-inputs",role..".txt"),Role=role,
            Sha256=hash.sha256(bytes.new(raw)):upper()}
    end
    local original,schedule=m.materialize(stock,map,anchor,receipt)
    controls(original,anchor)
    original.MinimumAnchorLeadTicks=nil
    original.Signals["host-ready"].Stream=nil
    original.Mode,original.AnchorSourceTick,original.AnchorLeadTicks="Full",source,anchor-source
    original.OriginalSteps,original.OriginalProtectedControls=original.Steps,original.ProtectedControls
    original.OriginalStepCount,original.OriginalSampleCount,original.OriginalDeliveryCount=46,25,44
    original.Expected={}
    for _,sample in ipairs(stock.Samples) do original.Expected[sample.Id]=sample end
    local projected=m.projection(original,schedule,map,anchor,exercise)
    local split=exercise=="FullDisplay"
    assert(#projected.Steps==(split and 44 or 46) and #projected.ProtectedControls==(split and 8 or 10)
        and projected.D29Exercise==exercise and (projected.FullDisplay~=nil)==split,"incorrect D29 projection")
    return original,projected,receipt.Scripts
end

local function check_plan(ctx,stock,map,plan,file,exercise,files,src)
    assert(not ctx.cancelled() and path.is_absolute(file) and path.filename(file)=="materialized-plan.json")
    local root=path.directory(file)
    local original,projected,refs=recipe(root,stock,map,exercise,plan.AnchorTick,plan.AnchorSourceTick)
    assert(m.same(projected,plan),"original Full plan differs from authored exercise")
    for _,ref in pairs(refs) do
        src.read(ref.Path,ref.Sha256,false,65536)
        if files then files[ref.Path]=ref.Sha256 end
    end
    return original,refs
end

-- Supply only public plan inputs for a separate reviewer. The display
-- Application and the denial log pins, peer run and observations are external.
function handoff(ctx,input,flags,binding,file)
    local review,map,stock,expected,data=prepared(ctx,input,flags)
    local split=review.Case=="FullDisplay"
    assert(binding.ClaimsOnly==true and binding.Case==review.Case and binding.ReviewRef==review.ReviewRef
        and binding.ScenarioSha256==review.ScenarioSha256 and binding.Run==binding.Session
        and (integer(binding.Run) or ids.wide(binding.Run)),"changed Full selection")
    assert((split and binding.NativeCaseExpected=="D29Display" and (integer(binding.HostProcess) or ids.wide(binding.HostProcess)))
        or (not split and binding.NativeCaseExpected=="AddonDenial" and binding.HostProcess==json.purenull),
        "changed display or denial startup binding")
    assert(file==path.join(ctx.work_dir,"materialized-plan.json"),"wrong Full run directory")
    local src=import("sources",{rootdir=path.join(dir,"../session"),anonymous=true})
    local raw,digest=src.read(file)
    local selected=data.decode(raw,file)
    local original,refs=check_plan(ctx,stock,map,selected,file,review.Case,nil,src)
    local out={Case=review.Case,ScriptReferences=refs}
    if split then
        out.Plan={ControlExercise=review.Case,OriginalPlan=original,PlanSha256=digest,
            AnchorSourceTick=original.AnchorSourceTick,AnchorLeadTicks=original.AnchorLeadTicks,
            Expected={Scope="windows-live",Samples=expected}}
    else
        out.Denial={Subject="addon-read-denial",OriginalPlan=original,PlanSha256=digest,ReviewRef=review.ReviewRef}
        out.DenialBeginOffset=1361
        out.DenialAcknowledgementDeadlineOffset=1376
    end
    input.verify()
    assert(not ctx.cancelled() and hash.sha256(file):upper()==digest,"changed Full plan")
    return out
end

function verify_closed(ctx,state,original,src)
    local startup=state.launcher.d29StartupBinding
    local stock,map,_,pins=source_data(ctx,state.files)
    assert(type(startup.ReviewRef)=="string" and startup.ReviewRef:match("%S") and
        startup.Case==state.plan.D29Exercise,"unreviewed D29 case")
    if startup.ScenarioSha256==pins.ScenarioSha256 then
        -- Historical closed captures predate the portable execution format.
        assert(state.plan.Mode==nil and state.plan.OriginalSteps==nil and
            original.Mode==nil and original.OriginalSteps==nil,"legacy scenario cannot label a portable plan")
    else
        assert(startup.ScenarioSha256==pins.StockDigest:upper() and
            (state.launcher.command~="live-session" or startup.ScenarioSha256==state.launcher.scenarioSha256) and
            state.plan.AnchorSourceTick==state.launcher.anchorSourceTick and
            state.plan.AnchorLeadTicks==state.launcher.anchorLeadTicks,"changed portable Full source")
        local authored=check_plan(ctx,stock,map,state.plan,state.paths.Plan,startup.Case,state.files,src)
        assert(m.same(original,authored),"reviewed original differs from unprojected Full plan")
    end
    return stock
end


-- Take the byte digests from the producer's original, successful native
-- readback. A later consumer cannot use a pin computed from a fresh read.
function application_pins(state,application)
    local root=path.directory(state.paths.Plan)
    local result={}
    for key,leaf in pairs({RequestSha256="full-request-source.json",ResultSha256="full-native-return.json"}) do
        local file=path.join(root,leaf)
        local digest=state.application_files and state.application_files[file]
        assert(pin(digest) and state.files[file]==digest and
            not os.islink(file) and hash.sha256(file):upper()==digest,"Changed or missing original Full application source")
        result[key]=digest
    end
    assert(result.RequestSha256==application.RequestSha256,"Different original Full request bytes")
    return result
end

-- Compare the transported application with the actual native return and the
-- closed original Host journal. The independent review envelope stays separate.
function read_closed_application(state,expected,pins)
    local startup,plan=state.launcher.d29StartupBinding,state.plan
    local host,client=state.records.Host,state.records.B
    assert(plan.Mode=="Full" and plan.D29Exercise=="FullDisplay" and startup.ClaimsOnly==true and
        startup.Case=="FullDisplay" and startup.NativeCaseExpected=="D29Display" and
        startup.Run==state.launcher.sessionId and startup.Session==state.launcher.sessionId and
        startup.HostProcess==host.identity and pin(startup.ScenarioSha256) and
        startup.ScenarioSha256==state.launcher.scenarioSha256 and expected.ScenarioSha256==startup.ScenarioSha256,
        "Different original Full display startup")
    assert(shape(pins,"RequestSha256 ResultSha256") and pin(pins.RequestSha256) and pin(pins.ResultSha256) and
        pins.RequestSha256==expected.RequestSha256,"Missing or different original Full application pins")
    local opts={rootdir=path.join(dir,"../session"),anonymous=true}
    local native=import("viewer_application",opts)
    local actual=native.retained(state,pins.RequestSha256,pins.ResultSha256)
    assert(m.same(actual,expected),"Transported Full application differs from closed native sources")
    local request,event,journal=actual.Request,actual.Event,state.journal
    local admission=journal.admissions[client.baselineEpoch]
    local base=journal.commits[state.launcher.anchorSourceTick]
    assert(admission and base and admission.sequence==request.admission.sequence and
        admission.tick==request.admission.tick and admission.player==request.admission.player and
        admission.peer==request.admission.peer and admission.epoch==request.admission.epoch and
        base.sequence==request.anchorSource.sequence and base.tick==request.anchorSource.tick and
        base.sequence<admission.sequence and plan.AnchorTick==request.expected.anchor and
        plan.AnchorTick==state.launcher.anchorTick,"Different original Full application anchor or B admission")
    local count=0
    for _,row in ipairs(journal.rows) do
        if row.kind=="viewerDisplaySettings" then
            assert(row.sequence==event.sequence,"Repeated Full settings application")
            count=count+1
        end
    end
    assert(count==1,"Missing original Full settings application")

    local result=application_pins(state,actual)
    assert(m.same(pins,result),"Original Full request or native return bytes differ from the launcher")
    return actual,result
end
