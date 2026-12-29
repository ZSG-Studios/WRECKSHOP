-- Match independently supplied display evidence to the original public
-- request and retained native return. Never derive an outcome from a request.
local ids=import("identity",{rootdir=os.scriptdir(),anonymous=true})
local src=import("sources",{rootdir=os.scriptdir(),anonymous=true})
local m=import("materialize",{rootdir=path.join(os.scriptdir(),"../plan"),anonymous=true})

function project(wire,source,result,header,row)
    local count=0
    for _ in pairs(wire) do count=count+1 end
    assert(count==7 and wire.schema==1 and wire.mode=="Full" and src.pin(source)
        and src.pin(wire.scenario_sha256),"wrong native display request identity")
    local request={schemaVersion=wire.schema,mode=wire.mode,scenarioSha256=wire.scenario_sha256,
        expected=wire.expected,admission=wire.admission,anchorSource=wire.anchor_source,anchorLeadTicks=wire.anchor_lead_ticks}
    assert(request.anchorLeadTicks==2700 and request.admission and request.anchorSource,
        "reviewed application differs from native request")
    local id,outcome=result.identity,result.outcome
    assert(header.kind=="authorityCapture" and header.schemaVersion==1 and id.role=="authority"
        and src.positive(id.run_id) and src.positive(id.session_id) and src.positive(id.process)
        and header.runId==id.run_id and header.sessionId==id.session_id and header.process==id.process
        and wire.expected.run==ids.decimal(id.run_id) and wire.expected.session==ids.decimal(id.session_id)
        and wire.expected.host==id.process,"native display return belongs to another Host")
    assert(outcome.kind=="Ok" and outcome.reason==nil and row.kind=="viewerDisplaySettings"
        and row.result=="accepted" and row.reason==nil and type(outcome.accepted)=="table"
        and m.same(outcome.accepted,wire.expected),"missing actual native display acceptance")
    local settings=outcome.accepted
    assert(src.positive(settings.viewer_b) and src.positive(settings.anchor) and
        src.positive(wire.admission.peer) and src.positive(wire.admission.epoch) and
        settings.viewer_b==wire.admission.player and settings.viewer_b==row.viewer and
        settings.anchor==row.anchorTick and settings.anchor-wire.anchor_source.tick==2700 and
        row.bPeer==wire.admission.peer and row.bEpoch==wire.admission.epoch and
        #settings.fences==3 and #settings.trigger_ticks==3 and
        m.same(row.fences,settings.fences) and m.same(row.triggerTicks,settings.trigger_ticks),
        "display journal settings differ from native return")
    for i=1,3 do
        assert(settings.trigger_ticks[i]==settings.anchor+1240+80*(i-1) and
            settings.fences[i]==settings.trigger_ticks[i]+40,"wrong display trigger or fence")
    end
    assert(src.positive(result.sequence) and src.positive(result.tick) and
        result.sequence==row.sequence and result.tick==row.tick and result.source_sha256==source
        and result.scenario_sha256==wire.scenario_sha256 and row.sourceSha256:upper()==source
        and row.scenarioSha256:upper()==result.scenario_sha256 and row.admissionSequence==wire.admission.sequence
        and row.anchorSourceSequence==wire.anchor_source.sequence and row.sequence>row.admissionSequence
        and row.sequence>row.anchorSourceSequence and row.tick>=wire.admission.tick
        and row.tick<wire.expected.trigger_ticks[1],"display return differs from original journal occurrence")
    local event={kind="fullDisplaySettingsApplication",status=row.result,sequence=result.sequence,tick=result.tick,
        scenarioSha256=result.scenario_sha256,requestSha256=result.source_sha256,accepted=outcome.accepted,
        admissionSequence=row.admissionSequence,anchorSourceSequence=row.anchorSourceSequence}
    return {Request=request,RequestSha256=source,ScenarioSha256=result.scenario_sha256,AuthorityHeader=header,Event=event}
end

-- The closing owner supplies the original lossless journal and run directory.
-- An independent reviewer still has to pin and compare the published envelope.
function retained(state,request_sha,result_sha)
    assert(state.plan.D29Exercise=="FullDisplay" and state.plan.Mode=="Full" and src.pin(request_sha),
        "missing portable display application input")
    local function read(name,pin)
        local file=path.join(path.directory(state.paths.Plan),name)
        local raw,sha=src.read(file,pin,false,4096)
        state.application_files=state.application_files or {}
        local prior=state.application_files[file]
        assert(state.files[file]==prior and (not prior or prior==sha),"reused or changed Full application file")
        state.files[file],state.application_files[file]=sha,sha
        return state.data.decode(raw,name),sha
    end
    local wire,source=read("full-request-source.json",request_sha)
    local result=read("full-native-return.json",result_sha)
    local row=assert(state.journal.rows[result.sequence],"no corresponding display journal event")
    return project(wire,source,result,state.journal.header,row)
end

function verify(state,app)
    assert(m.same(retained(state,app.RequestSha256),app),"independent display application differs from native sources")
    return true
end
