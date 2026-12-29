-- Pin both the producer order and the full sibling selections. Supplemental cases
-- participate in the verdict even when the original transcript omitted their names.
local producers = {
    {"graph-row-order", {"launch-graph", 14}},
    {"compare-row-order", {"gameplay-compare", 22}},
    {"observations-and-projection-rows", {"gameplay-observations", 16}, {"rendering-display", 28},
         {"gameplay-full-plan", 70}, {"gameplay-d29", 5}},
    {"trace-verdicts", {"gameplay-trace", 56}, {"gameplay-movement", 15}},
    {"performance-and-h11-rows", {"rendering-performance", 18}, {"rendering-physics", 68}},
    {"impairment-row-order", {"gameplay-impairment", 16}},
    {"pins-run-summary", {"launch-pins", 19}},
    {"rejoin-plans-and-receipts", {"gameplay-rejoin", 40}}
}

-- Only these producers build a host tool. Their build backends own linker
-- verification. Rendering must keep build options out of its analyzer request.
local native = {["rendering-display"]=true, ["rendering-performance"]=true,
                ["rendering-physics"]=true, ["gameplay-rejoin"]=true}

function inventory(ctx)
    local registry = import("tools.pipeline.core.registry", {rootdir=ctx.root, anonymous=true})
    local manifest = registry.read(ctx.suite_dir)
    local backend = import("tools.pipeline.backends." .. ctx.host .. ".launch",{rootdir=ctx.root,anonymous=true})
    local bindings = backend.fixture_inputs()
    local inputs = ctx.inputs
    for key, value in pairs(inputs) do
        assert(bindings.external_linker and (key == "Linker" or key == "LinkerSha256" or (bindings.apple_sdk and key == "SDKROOT"))
               and type(value) == "string" and value:match("%S"), "Unexpected launch-fixtures input " .. key)
    end
    assert((inputs.Linker ~= nil) == (inputs.LinkerSha256 ~= nil), "Supply Linker and LinkerSha256 together")
    if inputs.Linker then
        assert(path.is_absolute(inputs.Linker) and #inputs.LinkerSha256 == 64 and inputs.LinkerSha256:match("^%x+$"),
               "Expected an absolute Linker path and hexadecimal LinkerSha256")
    end
    if inputs.SDKROOT then assert(path.is_absolute(inputs.SDKROOT), "Expected an absolute SDKROOT path") end
    local selected = {}
    for _, row in ipairs(ctx.cases) do selected[row.id] = true end
    for i, producer in ipairs(producers) do
        assert(manifest.cases[i] and manifest.cases[i].id == producer[1], "launch-fixtures producer order differs")
        if bindings.external_linker and selected[producer[1]] then
            for j = 2, #producer do
                local name = producer[j][1]
                if native[name] then
                    assert(inputs.Linker, name .. " requires Linker and LinkerSha256 on Unix")
                end
            end
        end
    end
end

-- Use the original LIVE-01 order and the frozen EN71/D29 follow-up rows,
-- independently of the sibling-to-transcript mappings in cases/*.json.
local function transcript(ctx, id, data)
    if id == "compare-row-order" then
        local expected = data.read(path.join(ctx.root, "tools/tests/expected.json"))
        local labels
        for _, suite in ipairs(expected.Suites) do
            if suite.Id == "live-observation-fixture" then
                assert(not labels and suite.Check == "LIVE-01" and suite.State == "current"
                       and data.is_array(suite.Cases) and #suite.Cases == 20, "Invalid comparison transcript")
                labels = suite.Cases
            end
        end
        return assert(labels, "Missing LIVE-01 comparison transcript")
    end
    if id == "observations-and-projection-rows" or id == "performance-and-h11-rows" then
        local rows = data.read(path.join(ctx.suite_dir, "transcript.json"))
        assert(rows.schema == 1 and data.is_array(rows.observations) and #rows.observations == 88
               and data.is_array(rows.performance) and #rows.performance == 58, "Incomplete follow-up transcript")
        return id == "observations-and-projection-rows" and rows.observations or rows.performance
    end
end

local function prepare(ctx, spec, dir, registry, sources)
    local route
    for _, candidate in ipairs(producers) do
        if candidate[1] == spec.id then route = candidate end
    end
    assert(route and #spec.siblings == #route - 1, "Invalid fixture producer selection")
    local plans = {}
    for i, expected in ipairs(spec.siblings) do
        local name, count = route[i+1][1], route[i+1][2]
        assert(expected.name == name and #expected.rows == count, name .. " expected inventory differs")
        local sibling = path.join(ctx.root, "tools/tests/suites", name)
        local plan = registry.read(sibling)
        assert(plan.name == name and #plan.cases == count, name .. " incomplete registration")
        for index, row in ipairs(plan.cases) do
            assert(row.id == expected.rows[index].id and row.file == "cases/" .. row.id .. ".json",
                   name .. "/" .. row.id .. " unexpected case or source at " .. index)
        end
        plan.scope, plan.work_dir = "suite", path.join(dir, tostring(i))
        plan.sources = sources.capture(ctx, plan)
        table.insert(plans, plan)
    end
    return plans
end

local function invoke(ctx, plan, runner, registry, data, sources)
    assert(ctx.cancelled() == false, "cancelled before " .. plan.name)
    sources.check(ctx, plan, plan.sources, "before nested dispatch")
    local work = plan.work_dir
    assert(not os.exists(work) and not os.islink(work), "Reused producer directory")
    os.mkdir(work)
    assert(os.isdir(work) and not os.islink(work), "Invalid producer directory")
    data.write(path.join(work, "sources.json"), plan.sources)
    local child = registry.copy(ctx)
    child.name, child.suite_dir, child.coordinator = plan.name, plan.suite_dir, plan.coordinator
    child.cases, child.scope, child.work_dir = registry.copy(plan.cases), plan.scope, work
    child.inputs, child.on_case = native[plan.name] and registry.copy(ctx.inputs) or {}, nil
    local verdict = runner.invoke(child)
    assert(ctx.cancelled() == false, "cancelled after " .. plan.name)
    for i, row in ipairs(verdict.cases) do
        assert(row.id == plan.cases[i].id and row.file == plan.cases[i].file,
               plan.name .. " returned an out-of-order verdict at " .. i)
    end
    data.write(path.join(work, "verdict.json"), verdict)
    return verdict
end

local function receipt(data, plan, row)
    local name, id = plan.name, row.id
    local file = path.join(plan.suite_dir, row.file)
    local spec = data.read(file)
    local rendering = name:match("^rendering%-")
    local folder = rendering and path.join(plan.work_dir, "rendering", id) or path.join(plan.work_dir, id)
    assert(os.isdir(folder) and not os.islink(folder) and spec.id == id, name .. "/" .. id .. " invalid case evidence")
    local result = data.read(path.join(folder, rendering and "result.json" or "verification.json"))
    assert(result.id == id and result.file == row.file and result.result == "pass", name .. "/" .. id .. " missing pass")
    if rendering then
        local json = import("core.base.json", {anonymous=true})
        assert(result.suite == name and result.scope == "suite" and result.source == spec.source
               and result.evidence ~= nil and result.evidence ~= json.purenull and result.evidence ~= false
               and result.caseSha256 == hash.sha256(file):upper(), name .. "/" .. id .. " missing native evidence")
    elseif name:match("^gameplay%-") then
        local input = data.read(path.join(folder, "gameplay-input.json"))
        assert(input.suite == name and input.scope == "suite" and input.id == id and input.file == row.file
               and input.sha256 == hash.sha256(file), name .. "/" .. id .. " mismatched fixture evidence")
        if name == "gameplay-observations" or name == "gameplay-impairment" then
            local simulation = data.read(path.join(folder, "simulation.json"))
            assert(simulation.caseId == id and simulation.caseSha256 == input.sha256:upper()
                   and simulation.refusal == spec.refusal, name .. "/" .. id .. " mismatched simulation evidence")
            if not spec.refusal then
                if name == "gameplay-observations" then
                    assert(data.is_object(simulation.capture) and data.is_array(simulation.capture.authority)
                           and data.is_array(simulation.capture.recipients), "Missing observation capture for " .. id)
                else
                    assert(data.is_array(simulation.decisions) and #simulation.decisions == #spec.events
                           and data.is_array(simulation.deliveries), "Missing impairment schedule for " .. id)
                end
            end
        elseif name == "gameplay-movement" then
            local movement = data.read(path.join(folder, "movement.json"))
            assert(movement.id == id and movement.kind == "offline-fixture" and movement.mode == spec.mode
                   and movement.result == spec.expect, name .. "/" .. id .. " mismatched movement evidence")
        elseif name == "gameplay-rejoin" then
            local observed = data.read(path.join(folder, "observed.json"))
            assert(observed.suite == name and observed.id == id and observed.layer == "offline-replay"
                   and observed.observed == spec.expect, name .. "/" .. id .. " missing replay observation")
        end
    end
    return spec, folder
end

-- PK39 belongs to Gameplay. Consume its original pinned bytes in the case
-- directory, never a fresh serialization of a locally re-created fixture.
local function bridge(ctx, data, folder, label)
    local dir = path.join(ctx.root, "tools/pipeline/domains/gameplay/plan")
    local m = import("materialize", {rootdir=dir, anonymous=true})
    local observed_file = path.join(folder, "observed.json")
    assert(os.isfile(observed_file), "gameplay-full-plan must retain PK39 observed.json and original plan/review bytes")
    local observed = data.read(observed_file)
    assert(observed.suite == "gameplay-full-plan" and observed.scope == "suite"
           and observed.id == "closed-review-preserves-script-pins" and observed.observed == "pass",
           "Missing original PK39 bridge verdict")
    local function pinned(file, digest)
        local source = path.join(folder, file)
        assert(type(digest) == "string" and #digest == 64 and digest:match("^[A-F0-9]+$")
               and os.isfile(source) and not os.islink(source) and hash.sha256(source):upper() == digest,
               "Missing or changed Gameplay PK39 " .. file)
        local value = data.read(source)
        assert(hash.sha256(source):upper() == digest, "Changed Gameplay PK39 " .. file)
        return value
    end
    local plan = pinned("fixture-plan.json", observed.planSha256)
    local review = pinned("fixture-review.json", observed.reviewSha256)
    local _, _, receipt, annotation = m.load_inputs(dir)
    assert(m.same(plan, annotation) and #plan.Steps == 46 and plan.FullDisplay,
           "PK39 annotated plan differs from the reviewed input")
    annotation.FullDisplay = nil
    local original = review.Plan
    assert(data.is_object(review.Application) and data.is_object(review.Application.Request)
           and review.Application.Request.mode == "Full" and data.is_object(review.Application.Event)
           and review.Application.Event.status == "accepted" and data.is_object(original)
           and original.PlanSha256 == observed.planSha256 and original.AnchorSourceTick == 300
           and original.AnchorLeadTicks == 2700 and m.same(original.OriginalPlan, annotation)
           and m.same(original.Expected, data.read(path.join(dir, "../compare/checkpoints.json"))),
           "PK39 original review does not bind the pinned plan and checkpoints")
    for _, key in ipairs({"A:1", "B:1", "B:2"}) do
        local ref = receipt.Scripts[key]
        local file = path.join(folder, ref.Role .. ".txt")
        assert(os.isfile(file) and not os.islink(file) and hash.sha256(file):upper() == ref.Sha256
               and plan.Scripts[key].Sha256 == ref.Sha256, "Missing or changed Full plan script " .. key)
    end
    local expected = "PASS PK39 -> installed Full intake -> EV61; review=<SHA256> plan=<SHA256>; 46 ordered steps; 25/44; A:1,B:1,B:2"
    assert(label == expected, "Full review row differs")
    return (label:gsub("review=<SHA256>", "review=" .. observed.reviewSha256):gsub("plan=<SHA256>", "plan=" .. observed.planSha256))
end

local function structured(report, name, expected, actual, index)
    local trace = name == "gameplay-trace"
    local positive = index <= (trace and 7 or 2)
    local side = positive and "positive" or "negative"
    assert(expected.side == side, name .. " wrong verdict order at " .. actual.id)
    if trace then
        assert(type(actual.expect) == "string" and actual.expect ~= "" and (actual.expect == "pass") == positive,
               "Wrong trace polarity for " .. actual.id)
    elseif positive then
        assert(type(actual.expected) == "table" and not actual.refusal, "Missing observation result for " .. actual.id)
    else
        assert(type(actual.refusal) == "string" and actual.refusal ~= "", "Missing observation refusal for " .. actual.id)
    end
    table.insert(report[side], actual.id)
end

local function rejoin(report, expected, actual, folder, index)
    local kind = index <= 22 and "evidence" or index <= 24 and "plan" or index <= 32 and "dispatch" or "receipt"
    assert(expected.mode == kind and actual.mode == kind and actual.proof == expected.proof
           and actual.expect == expected.expect, "Wrong rejoin contract for " .. actual.id)
    if kind == "plan" then
        assert(actual.expect == "pass" and actual.proof == actual.id)
        table.insert(report.plans, folder)
        if index == 24 then
            assert(#report.plans == 2)
            table.insert(report.rows, "Passed two rejoin plans and 22 disproof fixtures. Inputs: " .. table.concat(report.plans, ", "))
        end
    elseif kind == "receipt" then
        local id = actual.id:match("^receipt%-(.+)$")
        assert(id and (actual.expect == "pass") == (index <= 34), "Wrong receipt verdict for " .. actual.id)
        table.insert(report.rows, "PASS rejoin receipt " .. id)
        if index == 40 then table.insert(report.rows, "Passed 2 rejoin receipt positives and 6 refusal fixtures.") end
    elseif kind == "evidence" then
        assert(actual.expect and actual.expect ~= "pass", "Missing rejoin refusal for " .. actual.id)
    end
end

local function collect(ctx, report, plan, verdict, expected, data, labels)
    local name = plan.name
    for index, row in ipairs(verdict.cases) do
        local spec, folder = receipt(data, plan, row)
        local wanted = expected.rows[index]
        if name:match("^rendering%-") then
            assert(spec.selector == (wanted.selector or row.id), "Native selector differs for " .. row.id)
        end
        if name == "gameplay-trace" or name == "gameplay-observations" then
            structured(report, name, wanted, spec, index)
        elseif name == "gameplay-rejoin" then
            rejoin(report, wanted, spec, folder, index)
        elseif name == "gameplay-compare" then
            assert(type(spec.expect) == "string" and (spec.expect == "pass") == (index == 1),
                   "Wrong comparison verdict for " .. row.id)
            local extra = row.id == "wrong-recovery-step" or row.id == "stale-movement-revision"
            assert((wanted.supplemental or false) == extra, "Wrong comparison membership for " .. row.id)
            if not extra then
                local value = labels[#report.rows + 1]
                assert(type(value) == "string" and value == wanted.value, "Comparison label differs for " .. row.id)
                table.insert(report.rows, "PASS " .. value)
            end
        elseif name == "launch-graph" or name == "gameplay-impairment" then
            table.insert(report.rows, "PASS " .. row.id)
        elseif name == "gameplay-full-plan" or name == "gameplay-d29"
                or name == "rendering-display" or name == "rendering-physics" then
            local label = wanted.label
            assert(type(label) == "string" and label:match("^PASS:? .+"), "Missing follow-up label for " .. row.id)
            if not wanted.supplemental then
                -- The performance summary precedes the first H11 follow-up.
                local position = #report.rows + (name == "rendering-physics" and 0 or 1)
                assert(label == labels[position], "Original follow-up label differs for " .. row.id)
                label = labels[position]
            end
            if name == "gameplay-full-plan" then
                assert(not wanted.supplemental and spec.expect and spec.expect == wanted.expect,
                       "Full plan verdict differs for " .. row.id)
                if row.id == "closed-review-preserves-script-pins" then label = bridge(ctx, data, folder, label) end
            elseif name == "gameplay-d29" then
                local suffix = row.id:gsub("^full%-display", "FullDisplay"):gsub("^addon%-denial", "AddonDenial")
                assert(not wanted.supplemental and label == "PASS d29-" .. suffix, "D29 row differs for " .. row.id)
            else
                assert(spec.label == label, "Rendering transcript differs for " .. row.id)
            end
            if not wanted.supplemental then table.insert(report.rows, label) end
        end
    end
    if name == "rendering-performance" then
        table.insert(report.rows, "Performance fixture: " .. #verdict.cases .. "/18 cases passed.")
    elseif name == "launch-pins" then
        table.insert(report.rows, "Live pin fixture cases passed: " .. plan.work_dir)
    end
    table.insert(report.siblings, {name=name, work=path.filename(plan.work_dir), completed=#verdict.cases})
end

function check(ctx, row, spec, case_dir)
    local options = {rootdir=path.join(ctx.root, "tools/pipeline/core"), anonymous=true}
    local registry = import("registry", options)
    local runner = import("runner", options)
    local sources = import("verification_sources", options)
    local data = import("data", options)
    local plans = prepare(ctx, spec, case_dir, registry, sources)
    local labels = transcript(ctx, row.id, data)
    local report = {producer=row.id, rows=data.array(), siblings=data.array()}
    if row.id == "trace-verdicts" or row.id == "observations-and-projection-rows" then
        report.positive, report.negative = data.array(), data.array()
    elseif row.id == "rejoin-plans-and-receipts" then
        report.plans = data.array()
    end
    for i, plan in ipairs(plans) do
        local verdict = invoke(ctx, plan, runner, registry, data, sources)
        collect(ctx, report, plan, verdict, spec.siblings[i], data, labels)
    end
    for _, plan in ipairs(plans) do sources.check(ctx, plan, plan.sources, "after nested dispatch") end
    local counts = {["graph-row-order"]=14, ["compare-row-order"]=20, ["observations-and-projection-rows"]=88,
                    ["trace-verdicts"]=0, ["performance-and-h11-rows"]=59, ["impairment-row-order"]=16,
                    ["pins-run-summary"]=1, ["rejoin-plans-and-receipts"]=10}
    assert(#report.rows == counts[row.id], "Incomplete fixture transcript for " .. row.id)
    return report
end
