-- Exercise the retained application reader with synthetic closed evidence.
local pcall = import("lib.lua.pcall", {anonymous=true})
local json = import("core.base.json", {anonymous=true})

local function closed_run(work, variant, data, sources)
    local dir = path.join(work, variant)
    assert(not os.exists(dir) and not os.islink(dir), "preserving closed application fixture")
    os.mkdir(dir)

    local session, host = 9, 100
    local scenario = string.rep("B", 64)
    local base = {kind="laneCommit", sequence=1, tick=300, snapshotStatus="observed"}
    local admission = {kind="admittedPeer", sequence=2, tick=400, player=2, peer=3, epoch=1}
    local anchor, acceptedTick = 3000, 500
    local settings = {
        run="9", session="9", host=host, viewer_b=admission.player, anchor=anchor,
        fences=data.array({4280, 4360, 4440}), trigger_ticks=data.array({4240, 4320, 4400})
    }
    local request = {
        schema=1, mode="Full", scenario_sha256=scenario, expected=settings,
        admission={sequence=admission.sequence, tick=admission.tick, player=admission.player,
            peer=admission.peer, epoch=admission.epoch},
        anchor_source={sequence=base.sequence, tick=base.tick}, anchor_lead_ticks=2700
    }
    local requestFile = path.join(dir, "full-request-source.json")
    local resultFile = path.join(dir, "full-native-return.json")
    data.write(requestFile, request)
    local requestPin = hash.sha256(requestFile):upper()
    local result = {
        identity={role="authority", run_id=session, session_id=session, process=host},
        source_sha256=requestPin, scenario_sha256=scenario, sequence=3, tick=acceptedTick,
        outcome={kind="Ok", accepted=settings}
    }
    data.write(resultFile, result)
    local pins = {RequestSha256=requestPin, ResultSha256=hash.sha256(resultFile):upper()}

    local header = {kind="authorityCapture", schemaVersion=1, runId=session, sessionId=session, process=host}
    local function settings_row(sequence)
        return {
            kind="viewerDisplaySettings", result="accepted", sequence=sequence, tick=acceptedTick,
            viewer=admission.player, anchorTick=anchor, bPeer=admission.peer, bEpoch=admission.epoch,
            fences=settings.fences, triggerTicks=settings.trigger_ticks, sourceSha256=requestPin,
            scenarioSha256=scenario, admissionSequence=admission.sequence, anchorSourceSequence=base.sequence
        }
    end
    local records = {header, base, admission}
    if variant ~= "missing-settings" then table.insert(records, settings_row(result.sequence)) end
    if variant == "duplicate-settings" then table.insert(records, settings_row(result.sequence + 1)) end
    local lastTick, written = 600, #records
    table.insert(records, {kind="hostStop", sequence=written, tick=lastTick, appExitCode=0})
    table.insert(records, {kind="end", complete=true, stopComplete=true, attempted=written, written=written,
        incompleteTicks=0, workerTelemetryDrops=0, droppedRecords=0, lastTick=lastTick})
    local lines = {}
    for i, record in ipairs(records) do lines[i] = json.encode(record, {pure=true}) end
    local journal = sources.journal(table.concat(lines, "\n") .. "\n", data, session, host, true)

    local state = {
        data=data, files={}, paths={Plan=path.join(dir, "materialized-plan.json")}, journal=journal,
        plan={Mode="Full", D29Exercise="FullDisplay", AnchorTick=anchor},
        records={Host={identity=host}, B={role="B", attempt=1, baselineEpoch=admission.epoch}},
        launcher={sessionId=session, scenarioSha256=scenario, anchorTick=anchor, anchorSourceTick=base.tick,
            d29StartupBinding={ClaimsOnly=true, Case="FullDisplay", NativeCaseExpected="D29Display",
                Run=session, Session=session, HostProcess=host, ScenarioSha256=scenario}}
    }
    local expected = {
        Request={schemaVersion=1, mode="Full", scenarioSha256=scenario, expected=settings,
            admission=request.admission, anchorSource=request.anchor_source, anchorLeadTicks=2700},
        RequestSha256=requestPin, ScenarioSha256=scenario, AuthorityHeader=header,
        Event={kind="fullDisplaySettingsApplication", status="accepted", sequence=3, tick=acceptedTick,
            scenarioSha256=scenario, requestSha256=requestPin, accepted=settings,
            admissionSequence=admission.sequence, anchorSourceSequence=base.sequence}
    }
    return {state=state, expected=expected, pins=pins, requestFile=requestFile, resultFile=resultFile}
end

function check(ctx, row, spec, work)
    assert(ctx.name == "gameplay-d29" and row.id == "full-viewer-application-from-closed-run" and spec.id == row.id)
    local root = path.join(ctx.root, "tools/pipeline/domains/gameplay")
    local core = import("data", {rootdir=path.join(ctx.root, "tools/pipeline/core"), anonymous=true})
    local identity = import("session.identity", {rootdir=root, anonymous=true})
    local sources = import("session.sources", {rootdir=root, anonymous=true})
    local full = import("plan.full", {rootdir=root, anonymous=true})
    local materialize = import("plan.materialize", {rootdir=root, anonymous=true})
    local data = identity.codec(root, core)

    local matched = closed_run(work, "matched", data, sources)
    local actual, pins = full.read_closed_application(matched.state, matched.expected, matched.pins)
    assert(materialize.same(actual, matched.expected) and materialize.same(pins, matched.pins),
        "closed application did not preserve the Host, B admission, anchor, event, or source pins")
    assert(matched.state.application_files[matched.requestFile] == pins.RequestSha256 and
        matched.state.application_files[matched.resultFile] == pins.ResultSha256 and
        hash.sha256(matched.requestFile):upper() == pins.RequestSha256 and
        hash.sha256(matched.resultFile):upper() == pins.ResultSha256, "original application files were not retained")

    for _, control in ipairs({
        {name="changed-request", file="requestFile", pin="RequestSha256"},
        {name="changed-return", file="resultFile", pin="ResultSha256"}
    }) do
        local fixture = closed_run(work, control.name, data, sources)
        local file = fixture[control.file]
        local raw = io.readfile(file, {encoding="binary"})
        io.writefile(file, raw .. " ", {encoding="binary"})
        assert(io.readfile(file, {encoding="binary"}) == raw .. " " and
            hash.sha256(file):upper() ~= fixture.pins[control.pin], "application mutation did not change the pinned bytes")
        local ok, reason = pcall(full.read_closed_application, fixture.state, fixture.expected, fixture.pins)
        io.writefile(file, raw, {encoding="binary"})
        assert(hash.sha256(file):upper() == fixture.pins[control.pin], "original application bytes were not restored")
        assert(not ok and tostring(reason):find("gameplay evidence differs from independent pin", 1, true) and
            fixture.state.files[file] == nil, control.name .. " did not refuse at the changed file: " .. tostring(reason))
        local otherFile = control.file == "requestFile" and fixture.resultFile or fixture.requestFile
        local otherPin = control.file == "requestFile" and fixture.pins.ResultSha256 or fixture.pins.RequestSha256
        assert(hash.sha256(otherFile):upper() == otherPin, "untouched application file changed")
    end

    for _, control in ipairs({
        {name="missing-settings", reason="missing actual native display acceptance"},
        {name="duplicate-settings", reason="Repeated Full settings application"}
    }) do
        local fixture = closed_run(work, control.name, data, sources)
        local ok, reason = pcall(full.read_closed_application, fixture.state, fixture.expected, fixture.pins)
        assert(not ok and tostring(reason):find(control.reason, 1, true) and
            fixture.state.files[fixture.requestFile] == fixture.pins.RequestSha256 and
            fixture.state.files[fixture.resultFile] == fixture.pins.ResultSha256,
            control.name .. " did not refuse after reading both original files: " .. tostring(reason))
    end
    return true
end
