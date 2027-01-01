-- Build the live-rendering-review full-display input from a synthetic closed run.
-- No client, server, GPU or analyzer: this proves assembly and refusals only.
local session, host = "639341386182508666", "639341386182508667"
local ids = {A="639341386182508669", B="639341386182508671"}
local anchor = 3485

local function modules(ctx)
    local dir = path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local opt = {rootdir=dir,anonymous=true}
    local identity = import("session.identity",opt)
    local data = identity.codec(dir,import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true}))
    local src = import("session.sources",opt)
    local producer = import("full_display_input",
        {rootdir=path.join(ctx.root,"tools/pipeline/domains/rendering"),anonymous=true})
    return identity, data, src, producer
end

local function closed_run(ctx, work, name, change)
    local identity, data, src, producer = modules(ctx)
    local dir = path.join(work,name)
    assert(not os.exists(dir),"preserving closed run fixture")
    os.mkdir(dir)
    local files, paths, pins = {}, {}, {}
    local function save(leaf, raw)
        local file = path.join(dir,leaf)
        io.writefile(file,raw,{encoding="binary"})
        files[file] = src.digest(raw)
        return file, files[file]
    end
    local function wide(value) return data.decode(value,"fixture identity") end
    for key,entry in pairs({Launcher={"launcher.json",'{"runId":"full-fixture","sessionId":' .. session .. '}'},
                            Receipt={"result.json",'{"run":"full-fixture"}'},
                            Plan={"materialized-plan.json",'{"AnchorTick":3485}'}}) do
        paths[key], pins[key] = save(entry[1],entry[2])
    end
    local reviewed = {Plan={PlanSha256=pins.Plan,OriginalPlan={AnchorTick=anchor}},Application={RequestSha256=pins.Plan}}
    if change=="other-plan" then reviewed.Plan.PlanSha256 = pins.Receipt end
    if change=="no-original" then reviewed.Plan.OriginalPlan = nil end
    local review = path.join(dir,"review.json")
    data.write(review,reviewed)
    local digest = hash.sha256(review):upper()

    local records, clients, captures = {Host={identity=wide(host),role="Host"}}, {}, {}
    for role,process in pairs(ids) do
        records[role] = {identity=wide(process),role=role,log="client-" .. role:lower() .. ".log"}
        local seen = {line=7,tick=anchor,epoch=role=="A" and 1 or 2,baseline=true,bodyId=wide(session),
            owner=role=="A" and data.decode("null") or wide(ids.B),positionMm={-100,0,0},revision=0,contacts=0}
        local cues = role=="A" and {{line=9,tick=anchor+1,id=3,deliveredThrough=anchor+2}} or {}
        clients[role] = {baseline=seen,snapshots={[anchor]=seen},cues=cues}
        captures[role] = {
            '{"kind":"capture","schemaVersion":1,"runId":' .. session .. ',"sessionId":' .. session ..
                ',"process":' .. process .. ',"role":"client"}',
            '{"kind":"end","attempted":0,"written":0,"droppedRecords":0}'}
    end
    local completions = data.array({{hostProcess=wide(host),workerProcess=wide(ids.A),disposition="validated",
        exchange={sequence=1},completion={sequence=1},workerReplyValues={sourceSequence=1},
        validatedWorkerReply={sourceSequence=1}}})
    local state = {data=data,paths=paths,pins=pins,files=files,launcher=data.read(paths.Launcher),
        receipt=data.read(paths.Receipt),plan=data.read(paths.Plan),records=records,clients=clients,captures=captures,
        journal={header={kind="authorityCapture"},rows={
            {sequence=1,kind="viewerDisplaySettings",tick=anchor+1,result="accepted",viewer=23,anchorTick=anchor},
            {sequence=2,kind="viewerDisplayScheduled",step="hidePosition",player=23,admissionSequence=1,
                anchorTick=anchor,stagedAfterTick=anchor+1240,targetTick=anchor+1241},
            {sequence=3,kind="viewerDisplay",step="hidePosition",player=23,anchorTick=anchor,
                targetTick=anchor+1241,tick=anchor+1241,outcome="applied"},
            {sequence=4,kind="hostStop",tick=anchor+1242}},
            footer={kind="end",attempted=4,written=4,droppedRecords=0}}}

    if change=="plan-changed" then io.writefile(paths.Plan,'{"AnchorTick":3486}',{encoding="binary"}) end
    if change=="review-changed" then io.writefile(review,"{}",{encoding="binary"}) end
    if change=="no-host" then records.Host = nil end
    if change=="no-snapshots" then clients.B.snapshots = {} end
    if change=="no-owner" then clients.A.baseline.owner = nil end
    if change=="no-cues" then clients.A.cues = nil end
    if change=="lossy-capture" then captures.A[2] = '{"kind":"end","droppedRecords":1}' end
    if change=="no-completions" then completions = data.array() end

    local out = path.join(dir,"full-display-input.json")
    local receipt = producer.record(state,src,identity,completions,{path=review,sha256=digest},out)
    return data, identity, receipt, paths, out
end

function check(ctx, row, spec, work)
    assert(spec.id==row.id and #spec.refusals>0,"wrong display input case")
    local data, identity, receipt, paths, out = closed_run(ctx,work,"kept")
    local fields = {}
    for key in pairs(receipt) do table.insert(fields,key) end
    table.sort(fields)
    assert(table.concat(fields," ")=="file sha256" and receipt.file=="full-display-input.json" and
        receipt.sha256==hash.sha256(out):upper(),"record shape or digest differs")
    local input = data.read(out)
    local keys = {}
    for key in pairs(input) do table.insert(keys,key) end
    table.sort(keys)
    assert(table.concat(keys," ")=="Completions Journal Launcher Plan Receipt Recipients Records Review",
        "envelope keys differ from the analyzer's eight arguments")
    local bytes = io.readfile(paths.Plan,{encoding="binary"})
    assert(#input.Review.PlanBytes==#bytes,"plan byte count differs")
    for i=1,#bytes do assert(input.Review.PlanBytes[i]==bytes:byte(i),"plan bytes differ") end
    local rows = input.Journal.Rows
    assert(data.is_array(rows) and #rows==4 and input.Journal.Footer.written==4,
        "display authority rows or footer did not survive the projection")
    local settings, scheduled, applied = rows[1], rows[2], rows[3]
    assert(settings.kind=="viewerDisplaySettings" and settings.sequence==1 and settings.tick==anchor+1 and
        settings.result=="accepted" and settings.viewer==23 and settings.anchorTick==anchor,
        "native display settings changed in the projection")
    assert(scheduled.kind=="viewerDisplayScheduled" and scheduled.sequence==2 and scheduled.step=="hidePosition" and
        scheduled.player==23 and scheduled.admissionSequence==1 and scheduled.anchorTick==anchor and
        scheduled.stagedAfterTick==anchor+1240 and scheduled.targetTick==anchor+1241,
        "native display scheduling changed in the projection")
    assert(applied.kind=="viewerDisplay" and applied.sequence==3 and applied.step=="hidePosition" and
        applied.player==23 and applied.anchorTick==anchor and applied.targetTick==anchor+1241 and
        applied.tick==anchor+1241 and applied.outcome=="applied" and
        rows[4].kind=="hostStop" and rows[4].sequence==4 and rows[4].tick==anchor+1242,
        "native display application or terminal row changed in the projection")
    local a, b = input.Recipients.A.Observations, input.Recipients.B.Observations
    assert(identity.decimal(input.Launcher.sessionId)==session and a.baseline.bodyId==session and
        a.baseline.owner==data.decode("null") and b.baseline.owner==ids.B and
        b.snapshots[tostring(anchor)].tick==anchor and input.Review.ControlExercise==nil,
        "identities or snapshots were not carried exactly")
    local cue = a.cues[1]
    assert(#a.cues==1 and cue.id=="3" and cue.tick==anchor+1 and cue.deliveredThrough==anchor+2 and
        data.is_array(b.cues) and #b.cues==0,"cue deliveries were not carried")
    for i,refusal in ipairs(spec.refusals) do
        local _, _, refused = closed_run(ctx,work,"refused-" .. i,refusal.change)
        assert(refused.file==nil and refused.error==refusal.reason,
            "expected refusal [" .. refusal.reason .. "], observed [" .. tostring(refused.error) .. "]")
    end
    return true
end
