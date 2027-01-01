-- Exercise the producer's selected FullDisplay branch with a materialized plan.
function check(ctx, row, spec, work)
    assert(spec.id == row.id and spec.exercise == "FullDisplay", "wrong selected display input case")
    local gameplay = path.join(ctx.root, "tools/pipeline/domains/gameplay")
    local options = {rootdir = gameplay, anonymous = true}
    local identity = import("session.identity", options)
    local sources = import("session.sources", options)
    local materialize = import("plan.materialize", options)
    local data = identity.codec(gameplay, import("data", {
        rootdir = path.join(ctx.root, "tools/pipeline/core"), anonymous = true}))
    local producer = import("full_display_input", {
        rootdir = path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous = true})

    local stock, display, receipt = materialize.load_inputs(path.join(gameplay, "plan"))
    local original, selected = materialize.project(stock, display, spec.anchor, receipt, spec.exercise)
    assert(original.D29Exercise == nil and selected.D29Exercise == "FullDisplay",
        "materialized display selection differs")

    local paths, pins, files = {}, {}, {}
    local function pin_input(key, name, value)
        local file = path.join(work, name)
        data.write(file, value)
        paths[key] = file
        pins[key] = hash.sha256(file):upper()
        files[file] = pins[key]
    end
    local session, host = 11, 12
    pin_input("Plan", "materialized-plan.json", selected)
    pin_input("Launcher", "launcher.json", {mode = "Full", sessionId = session, anchorTick = spec.anchor,
        materializedPlanSha256 = pins.Plan})
    pin_input("Receipt", "result.json", {mode = "Full", materializedPlanSha256 = pins.Plan})

    local state = {data = data, paths = paths, pins = pins, files = files,
        launcher = data.read(paths.Launcher), receipt = data.read(paths.Receipt), plan = data.read(paths.Plan),
        records = {Host = {role = "Host", identity = host}}, clients = {}, captures = {},
        journal = {header = {kind = "authorityCapture"},
            rows = {{kind = "hostStop", sequence = 1, tick = spec.anchor + 1}},
            footer = {kind = "end", attempted = 1, written = 1, droppedRecords = 0}}}
    for role, process in pairs({A = 13, B = 14}) do
        state.records[role] = {role = role, identity = process, log = "client-" .. role:lower() .. ".log"}
        local baseline = {line = 2, tick = spec.anchor, epoch = 1, baseline = true, bodyId = session,
            owner = data.decode("null"), positionMm = {0, 0, 0}, revision = 0, contacts = 0}
        state.clients[role] = {baseline = baseline, snapshots = {[spec.anchor] = baseline}, cues = {}}
        state.captures[role] = {
            string.format('{"kind":"capture","schemaVersion":1,"runId":%d,"sessionId":%d,"process":%d,"role":"client"}',
                session, session, process),
            '{"kind":"end","attempted":0,"written":0,"droppedRecords":0}'}
    end
    local completions = {{hostProcess = host, workerProcess = 15, exchange = {sequence = 1},
        completion = {sequence = 1}, workerReplyValues = {sourceSequence = 1},
        validatedWorkerReply = {sourceSequence = 1}}}

    local review = {Plan = {OriginalPlan = original, PlanSha256 = pins.Plan, ControlExercise = spec.exercise},
        Application = {RequestSha256 = pins.Plan, Event = {tick = spec.anchor + 1}}}
    local function record(name, destination)
        local file = path.join(work, name)
        data.write(file, review)
        return producer.record(state, sources, identity, completions,
            {path = file, sha256 = hash.sha256(file):upper()}, destination)
    end

    local output = path.join(work, "full-display-input.json")
    local kept = record("selected-review.json", output)
    assert(kept.file == "full-display-input.json" and kept.error == nil and
        kept.sha256 == hash.sha256(output):upper(), "selected display input receipt differs")

    local input = data.read(output)
    local projected = input.Review
    local keys = {}
    for key in pairs(projected) do table.insert(keys, key) end
    table.sort(keys)
    assert(table.concat(keys, " ") == "Application ControlExercise OriginalPlan PlanBytes PlanSha256",
        "selected review does not contain exactly the five analyzer fields")
    assert(input.Plan.D29Exercise == spec.exercise and projected.ControlExercise == spec.exercise and
        projected.PlanSha256 == pins.Plan and materialize.same(projected.OriginalPlan, original) and
        materialize.same(projected.Application, review.Application), "selected review fields differ")
    local bytes = io.readfile(paths.Plan, {encoding = "binary"})
    assert(data.is_array(projected.PlanBytes) and #projected.PlanBytes == #bytes,
        "selected plan byte count differs")
    for i = 1, #bytes do
        assert(projected.PlanBytes[i] == bytes:byte(i), "selected plan bytes differ at " .. i)
    end

    review.Plan.ControlExercise = nil
    local refused_output = path.join(work, "refused-display-input.json")
    assert(not os.exists(refused_output) and not os.islink(refused_output), "refusal destination exists")
    local refused = record("missing-control-review.json", refused_output)
    assert(refused.error == spec.missing_control_exercise and refused.file == nil and refused.sha256 == nil,
        "expected missing reviewed control exercise refusal, observed " .. tostring(refused.error))
    assert(not os.exists(refused_output) and not os.islink(refused_output), "refusal published display input")
    return true
end
