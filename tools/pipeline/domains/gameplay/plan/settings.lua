local function expected()
    return {run="9",session="9",host=100,viewer_b=72,anchor=3000,
            trigger_ticks={4240,4320,4400},fences={4280,4360,4440}}
end

local function header()
    return {kind="authorityCapture",schemaVersion=1,runId=9,sessionId=9,process=100}
end

-- Model acquired application and native journal as distinct observations.
function fixture(closure)
    local a, b = string.rep("A",64), string.rep("B",64)
    local request = {schemaVersion=1,mode="Full",scenarioSha256=a,anchorLeadTicks=2700,expected=expected(),
        admission={sequence=4,tick=3750,player=72,peer=12,epoch=2},anchorSource={sequence=1,tick=300}}
    local event = {kind="fullDisplaySettingsApplication",sequence=6,tick=3751,status="accepted",
        requestSha256=b,scenarioSha256=a,admissionSequence=4,anchorSourceSequence=1,accepted=expected()}
    local native = {kind="viewerDisplaySettings",sequence=6,tick=3751,result="accepted",admissionSequence=4,
        anchorSourceSequence=1,sourceSha256=b:lower(),scenarioSha256=a:lower(),viewer=72,anchorTick=3000,
        bPeer=12,bEpoch=2,triggerTicks={4240,4320,4400},fences={4280,4360,4440}}
    local schedule = {kind="viewerDisplayScheduled",sequence=9,player=72,anchorTick=3000,admissionSequence=4,
                      stagedAfterTick=4240,targetTick=4241,step="hidePosition"}
    local rows = {native,schedule}
    if closure then
        for i = 1, 9 do rows[i] = {kind="laneCommit",sequence=i} end
        rows[6],rows[9] = native,schedule
    end
    return {mode="Full",scenario=a,processB=102,opened=true,review=true,start=4239,returned=4239,
        envelope={Application={Request=request, RequestSha256=b, ScenarioSha256=a, AuthorityHeader=header(), Event=event}},
        binding={baseline=5,lead=2700},journal={Header=header(),Rows=rows},
        footer={kind="end",complete=true,stopComplete=true,incompleteTicks=0,workerTelemetryDrops=0,
                attempted=9,written=9,droppedRecords=0}}
end

function verify(f, same)
    if not f.opened then return "outside independently reviewed Full" end
    local app = f.envelope.Application
    if not app then return "Missing independently reviewed" end
    if not same(app.AuthorityHeader,header()) or not same(f.journal.Header,header()) then return "original Host capture" end
    local native, schedule, count = nil,nil,0
    for _, row in ipairs(f.journal.Rows) do
        if row.kind == "viewerDisplaySettings" then native,count=row,count+1 end
        if row.kind == "viewerDisplayScheduled" and not schedule then schedule = row end
    end
    if count ~= 1 then return "Missing or duplicate" end
    if native.result ~= "accepted" then return "refused or malformed" end
    local event, req = app.Event, app.Request
    if event.status ~= "accepted" then return "not accepted" end
    if f.binding.lead ~= 2700 then return "2700-tick anchor lead" end
    if not same(req.admission,{sequence=4,tick=3750,player=72,peer=12,epoch=2})
        or not same(req.anchorSource,{sequence=1,tick=300}) or req.anchorLeadTicks ~= f.binding.lead
        or not same(req.expected,expected()) or req.mode ~= "Full" or req.schemaVersion ~= 1 then
        return "original B and anchor sources"
    end
    for _, v in ipairs(native.fences) do
        if type(v) ~= "number" or v % 1 ~= 0 then return "display settings fences" end
    end
    if event.kind ~= "fullDisplaySettingsApplication" or event.sequence ~= native.sequence or native.sequence ~= 6
        or event.tick ~= native.tick or event.requestSha256 ~= app.RequestSha256
        or event.scenarioSha256 ~= app.ScenarioSha256 or req.scenarioSha256 ~= event.scenarioSha256
        or native.sourceSha256:upper() ~= event.requestSha256 or native.scenarioSha256:upper() ~= event.scenarioSha256
        or native.viewer ~= req.admission.player or native.anchorTick ~= req.expected.anchor
        or native.bPeer ~= req.admission.peer or native.bEpoch ~= req.admission.epoch
        or native.admissionSequence ~= req.admission.sequence or event.admissionSequence ~= native.admissionSequence
        or native.anchorSourceSequence ~= req.anchorSource.sequence or native.anchorSourceSequence ~= event.anchorSourceSequence
        or not same(native.fences,req.expected.fences) or not same(native.triggerTicks,req.expected.trigger_ticks)
        or not same(event.accepted,req.expected) then return "independently reviewed verdict" end
    if native.sequence <= f.binding.baseline or event.tick < 3751 then return "after original B baseline" end
    if native.tick >= req.expected.trigger_ticks[1] then return "wake window" end
    if not schedule or schedule.sequence <= native.sequence then return "precede scheduling" end
    return "pass",native,event.accepted
end

function closure(f, op, same)
    local submitted, read = false,false
    local function submit()
        if f.mode ~= "Full" or f.scenario ~= string.rep("A",64) then return "reviewed ordinary Full startup handoff" end
        if submitted or f.processB ~= 102 then return "original B readiness" end
        if f.start >= 4240 then return "original wake window" end
        submitted = true
        if f.returned >= 4240 then return "original wake window" end
        assert(f.envelope.Application.Request.expected.viewer_b == 72 and f.envelope.Application.Request.expected.host == 100)
    end
    local function close()
        if not submitted or op == "host-active" then return "original closed Host" end
        if read then return "closure was already checked" end
        read = true
        if op == "missing-result" then return "unavailable after Host closure" end
        local t = f.footer
        if not t.stopComplete or not t.complete or t.attempted ~= #f.journal.Rows or t.written ~= t.attempted
            or t.incompleteTicks ~= 0 or t.workerTelemetryDrops ~= 0 or t.droppedRecords ~= 0 then
            return "complete Full display authority footer"
        end
        for i,row in ipairs(f.journal.Rows) do assert(i == row.sequence) end
        local verdict, native = verify(f,same)
        if verdict == "pass" then assert(native == f.journal.Rows[6] and native.tick == 3751) end
        return verdict
    end
    local issue = submit()
    if op == "retry" then assert(submitted and issue == "original wake window"); return submit() end
    if issue then return issue end
    local result = close()
    if op == "host-active" then assert(not read) end
    if op == "read-twice" then assert(result == "pass" and read); return close() end
    return result
end
