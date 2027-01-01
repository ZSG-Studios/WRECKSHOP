local bytes = import("core.base.bytes", {anonymous = true})
local json = import("core.base.json", {anonymous = true})
local function digest(t) return hash.sha256(bytes.new(json.encode(t, {pure=true}))):upper() end
local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function edit(f,c)
    local op = c[1]
    if op == "set" or op == "remove" or op == "repin" then
        local dst, key = op == "repin" and f.annotation or f, nil
        for part in c[2]:gmatch("[^.]+") do
            if key then dst = assert(dst[key]) end
            key = tonumber(part) or part
        end
        assert(dst[key] ~= nil or key == "PlanBytes")
        dst[key] = c[3]
    elseif op == "alias-script" then f.receipt.Scripts["A:1"].Path = f.receipt.Scripts["B:1"].Path
    elseif op == "tamper-annotation" then f.annotation.AnchorTick = 0
    elseif op == "bad-annotation-pin" then f.pin = string.rep("9",64)
    elseif op == "bad-receipt-pin" then f.receiptPin = string.rep("9",64)
    elseif op == "tamper-stock" then f.stock = {}
    elseif op == "flat" then f.envelope = f.envelope.Plan
    elseif op == "swap-wake" then f.annotation.FullDisplay.Requests[1].WakeTick = 4241
    elseif op == "missing-native" then table.remove(f.journal.Rows,1)
    elseif op == "duplicate-native" then table.insert(f.journal.Rows,f.journal.Rows[1])
    elseif op == "apply-at" then
        f.envelope.Application.Event.tick = c[2]
        f.journal.Rows[#f.journal.Rows == 9 and 6 or 1].tick = c[2]
    elseif op == "retry" then f.returned = c[2]
    elseif op == "tamper-application" then f.envelope.Application.Event.tick = 3752
    elseif op == "bad-envelope-pin" then f.external = string.rep("9",64)
    elseif op then assert(op == "missing-result" or op == "host-active" or op == "read-twice", "unknown Full mutation") end
    if op == "repin" then
        f.pin = digest(f.annotation)
        f.envelope.Plan.PlanSha256,f.launch.materializedPlanSha256,f.closedPin = f.pin,f.pin,f.pin
    end
    if op ~= "bad-envelope-pin" and op ~= "tamper-application" then f.external = digest(f.envelope) end
end

local function inspect(f, m, display, pins, phase, settings)
    local fact = f.receipt
    if digest(f.stock) ~= f.stockPin then return "reviewed scenario bytes" end
    if digest(fact) ~= f.receiptPin then return "reviewed materialization receipt bytes" end
    if fact.AnchorTick ~= 3000 or fact.AnchorSourceTick ~= 300 or fact.AnchorLeadTicks ~= 2700 or
        fact.AnchorSourceTick + fact.AnchorLeadTicks ~= fact.AnchorTick then return "Full anchor" end
    for _, key in ipairs({"PlannerSha256","ScenarioSha256","InputSha256","ExpectedSha256"}) do
        if fact[key] ~= pins[key] then return "source preimage" end
    end
    local original, schedule = m.materialize(f.stock,display,fact.AnchorTick,fact)
    if not original then return schedule end
    if not f.review then return "Missing independently reviewed closed Full" end
    if f.mode ~= "Full" then return "requires an ordinary annotated Full" end
    local planPin = f.producer and hash.sha256(f.producer.plan):upper() or digest(f.annotation)
    if planPin ~= f.pin then
        return phase == "bridge" and "Materialized Full plan bytes differ" or "reviewed annotation bytes"
    end
    local reviewPin = f.producer and hash.sha256(f.producer.review):upper() or digest(f.envelope)
    if reviewPin ~= f.external then return "differs from the independent pin" end
    if not f.envelope.Plan then return "Full Plan and Application components" end
    if not f.envelope.Application then return "Missing independently reviewed Full Application" end
    local e = f.envelope.Plan
    if count(e) ~= 5 or not e.AnchorLeadTicks or not e.AnchorSourceTick or not e.Expected or not e.OriginalPlan or
        e.PlanSha256 ~= f.pin then return "Expected independently reviewed Full plan" end
    if f.launch.anchorTick ~= fact.AnchorTick or f.launch.anchorSourceTick ~= e.AnchorSourceTick or
        f.launch.anchorLeadTicks ~= e.AnchorLeadTicks or f.launch.materializedPlanSha256 ~= f.pin or f.closedPin ~= f.pin then
        return "Closed launcher anchor differs"
    end
    assert(m.same(original,e.OriginalPlan) and #original.Steps == 46 and not original.FullDisplay)
    original.FullDisplay = schedule
    if not m.same(original,f.annotation) then return "independently reconstructed plan differs" end
    local native, row, audience = settings.verify(f,m.same)
    if native ~= "pass" then return native end
    assert(row.sequence == 6 and audience.viewer_b == 72)
    return "pass"
end

local function selection(plan, exercise, reviewed)
    if exercise ~= reviewed then return "projection selection differs" end
    if plan.D29Exercise ~= exercise then return "annotation selection differs" end
    return "pass"
end

local function d29(ctx,m,stock,display,receipt,spec,work,pins,dir)
    local exercise = spec.exercise
    assert(spec.anchor == 4000 and display.Subject == "per-player-display" and display.SeparateSubject == "addon-read-denial")
    assert(display.ResumeMovementBefore == 1280 and table.concat(display.DenialControls,",") == "position-hidden,contact-hidden,grants-restored")
    if spec.probe == "separate" then
        local function check_sources(a,b)
            if hash.sha256(path.join(dir,a)):lower() ~= pins.StockDigest then return "stock first-playable scenario" end
            if hash.sha256(path.join(dir,b)):lower() ~= pins.DisplayDigest then return "SH50 authored D29 map" end
        end
        assert(check_sources("stock.json","stock.json") == "SH50 authored D29 map")
        assert(check_sources("display.json","display.json") == "stock first-playable scenario")
        return true
    end
    local original, projected = m.project(stock,display,spec.anchor,receipt,exercise,work)
    import("full_cases",{rootdir=dir,anonymous=true}).check(ctx,dir,m,stock,receipt,spec,work,pins,projected)
    local expected = "addon-disabled,movement-denied,position-hidden,contact-hidden,grants-restored,expired-generation,bad-second-command,bad-worker-reply,worker-interrupted,fresh-worker-control"
    assert(#original.Steps == 46 and not original.FullDisplay and not original.D29Exercise)
    assert(table.concat(original.ProtectedControls,",") == expected and #projected.Steps == spec.steps)
    assert(selection(projected,exercise,exercise) == "pass")
    local other = exercise == "FullDisplay" and "AddonDenial" or "FullDisplay"
    if spec.probe == "binding" then
        assert(selection(projected,exercise,other) == "projection selection differs")
        projected.D29Exercise = nil
        assert(selection(projected,exercise,exercise) == "annotation selection differs")
        return true
    end
    assert(spec.probe == "projection")
    local deadlines = {}
    for i,s in ipairs(projected.Steps) do
        if s.Action == "Control" then
            assert(s.Provider == "Daybreak" and s.Control == projected.ProtectedControls[#deadlines+1])
            table.insert(deadlines,s.BeforeTick)
            if s.Control == "grants-restored" and exercise == "FullDisplay" then
                assert(projected.Steps[i+1].Signal == "position-hidden" and s.BeforeTick == 5280)
            end
        end
    end
    assert(m.same(deadlines,spec.deadlines))
    if exercise == "FullDisplay" then
        assert(#deadlines == 8 and projected.ProtectedControls[3] == "grants-restored")
        local records = {Host={identity=100},A={},B={}}
        local reader = import("display",{rootdir=path.join(dir,"../session"),anonymous=true})
        local launcher = {sessionId=9,anchorTick=4000,anchorSourceTick=1300,anchorLeadTicks=2700}
        local journal = {
            header={kind="authorityCapture",schemaVersion=1,runId=9,sessionId=9,process=100},
            rows={{kind="laneCommit",sequence=1,tick=1300,snapshotStatus="observed",snapshot={bodyId=17}},
                  {kind="viewerDisplaySettings",sequence=2}},
            footer={attempted=2,written=2,droppedRecords=0}}
        local function inspect_binding(plan)
            return reader.bind(plan,projected,records,launcher,journal,m,display)
        end
        assert(inspect_binding(original) == "A original process")
        assert(inspect_binding(projected) == "complete unannotated Full movement plan")
        journal.footer.droppedRecords=1
        assert(inspect_binding(original) == "D29 journal differs")
        journal.footer.droppedRecords=0
        records.A,records.B={identity=101,role="A",attempt=1},{identity=102,role="B",attempt=1}
        assert(inspect_binding(original) == "pass")
        assert(selection(projected,exercise,other) == "projection selection differs")
        for i,r in ipairs(projected.FullDisplay.Requests) do
            assert(r.WakeTick == 5240 + 80*(i-1) and r.BeforeTick == r.WakeTick+40)
        end
    else
        assert(#deadlines == 10 and not projected.FullDisplay and table.concat(projected.ProtectedControls,",") == expected)
    end
    return true
end

function check(ctx,row,spec,work)
    if ctx.name == "gameplay-d29" and spec.reader then
        return import("denial_readers",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row,spec,work)
    end
    if ctx.name == "gameplay-d29" and
        spec.native_source == "tools/tests/suites/gameplay-d29/cases/full-display-input-from-closed-run.lua" then
        return import("cases.full-display-input-from-closed-run",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row,spec,work)
    end
    if ctx.name == "gameplay-d29" and
        spec.native_source == "tools/tests/suites/gameplay-d29/cases/full-display-input-selected-exercise.lua" then
        return import("cases.full-display-input-selected-exercise",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row,spec,work)
    end
    if ctx.name == "gameplay-d29" and
        spec.native_source == "tools/tests/suites/gameplay-d29/cases/full-viewer-application-from-closed-run.lua" then
        return import("cases.full-viewer-application-from-closed-run",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row,spec,work)
    end
    if ctx.name == "gameplay-d29" and
        spec.native_source == "tools/tests/suites/gameplay-d29/cases/cue-completion-before-loss.lua" then
        return import("cases.cue-completion-before-loss",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx)
    end
    if ctx.name == "gameplay-full-plan" and
        spec.native_source == "tools/tests/suites/gameplay-full-plan/viewer_settings.lua" then
        return import("viewer_settings",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,row,spec,work)
    end
    local dir = path.join(ctx.root,"tools/pipeline/domains/gameplay/plan")
    local m = import("materialize",{rootdir=dir,anonymous=true})
    local settings = import("settings",{rootdir=dir,anonymous=true})
    local stock,display,receipt,annotation,pins = m.load_inputs(dir)
    if ctx.name == "gameplay-d29" then return d29(ctx,m,stock,display,receipt,spec,work,pins,dir) end
    local f = settings.fixture(spec.phase == "closure")
    f.stock, f.receipt, f.annotation = stock,receipt,annotation
    f.stockPin,f.receiptPin,f.pin = digest(stock),digest(receipt),digest(annotation)
    local original, schedule = m.materialize(stock,display,3000,receipt,work)
    assert(original,schedule)
    assert(m.same(schedule,annotation.FullDisplay) and original.Signals["position-hidden"].Tick == 4294)
    f.envelope.Plan = {PlanSha256=f.pin,OriginalPlan=original,Expected=json.loadfile(path.join(dir,"../compare/checkpoints.json")),
                       AnchorSourceTick=300,AnchorLeadTicks=2700}
    f.launch = {anchorTick=3000,anchorSourceTick=300,anchorLeadTicks=2700,materializedPlanSha256=f.pin}
    if row.id == "closed-review-preserves-script-pins" then
        local bridge = import("bridge",{rootdir=dir,anonymous=true})
        return bridge.check(ctx,row,spec,work,dir,f,m,function()
            return inspect(f,m,display,pins,"bridge",settings)
        end)
    end
    f.closedPin,f.external = f.pin,digest(f.envelope)
    assert(inspect(f,m,display,pins,"bridge",settings) == "pass","original Full control failed")
    edit(f,spec.change)
    if spec.change[1] ~= "bad-receipt-pin" then f.receiptPin=digest(f.receipt) end
    local outcome
    if spec.phase == "closure" then outcome = settings.closure(f,spec.change[1],m.same)
    elseif spec.phase == "settings" then outcome = settings.verify(f,m.same)
    else outcome = inspect(f,m,display,pins,spec.phase,settings) end
    for expected in spec.expect:gmatch("[^|]+") do if outcome == expected then return true end end
    raise("expected %s, observed %s",spec.expect,outcome)
end
