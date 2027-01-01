-- Pin both the producer order and the full sibling selections. Supplemental cases
-- participate in the verdict even when the original transcript omitted their names.
local producers = {
    {"graph-row-order", {"launch-graph", 14}},
    {"compare-row-order", {"gameplay-compare", 23}},
    {"observations-and-projection-rows", {"gameplay-observations", 16}, {"rendering-display", 29},
         {"gameplay-full-plan", 71}, {"gameplay-d29", 11}},
    {"trace-verdicts", {"gameplay-trace", 56}, {"gameplay-movement", 16}},
    {"performance-and-h11-rows", {"rendering-performance", 29}, {"rendering-physics", 69}},
    {"impairment-row-order", {"gameplay-impairment", 16}},
    {"pins-run-summary", {"launch-pins", 20}},
    {"rejoin-plans-and-receipts", {"gameplay-rejoin", 44}}
}

local direct = {"barrier-evidence", "contact-review", "selected-row-envelope", "contact-host-revalidation", "selected-original-acceptance",
                "contact-join", "selected-row-source-change", "selected-row-producer-boundary"}

-- Only these producers build a host tool. Their build backends own linker
-- verification. Rendering must keep build options out of its analyzer request.
local native = {["rendering-display"]=true, ["rendering-performance"]=true,
                ["rendering-physics"]=true, ["gameplay-rejoin"]=true}

local function ordinary_directory(parent, leaf)
    local dir = path.join(parent, leaf)
    assert(os.isdir(dir) and not os.islink(dir), "Missing or linked fixture directory " .. dir)
    return dir
end

local function run_identity(ctx)
    local pattern = ctx.slot and "^[%w_%-]+$" or "^[%w%-]+$"
    assert(type(ctx.run_id) == "string" and ctx.run_id:match(pattern),
           "Missing verification run identity")
end

local function isolated_suite_root(ctx)
    run_identity(ctx)
    local driver = ctx.slot_driver
    assert(type(ctx.slot) == "string" and #ctx.slot <= 24 and ctx.slot:match("^[a-z][a-z0-9%-]*$")
           and ctx.job and driver and driver.task == "ws-slot" and driver.isolated == true
           and type(driver.invoke_fixture) == "function" and ctx.cancelled() == false,
           "Missing active launch-fixtures slot admission")
    local parent = ordinary_directory(ctx.root, ".data")
    parent = ordinary_directory(parent, "tmp")
    parent = ordinary_directory(parent, "validation-" .. ctx.slot)
    assert(ctx.data_root == parent and os.getenv("WRECKSHOP_VALIDATION_DATA") == parent
           and os.getenv("WRECKSHOP_VALIDATION_SLOT") == ctx.slot
           and os.getenv("WRECKSHOP_VALIDATION_JOB") == ctx.job,
           "Wrong launch-fixtures slot ownership")
    for _, leaf in ipairs({"testing", "multiplayer", "launch-fixtures", ctx.run_id, "launch-fixtures"}) do
        parent = ordinary_directory(parent, leaf)
    end
    return parent
end

local function suite_root(ctx)
    if ctx.slot then
        local root = isolated_suite_root(ctx)
        assert(ctx.scope == "suite" and ctx.work_dir == root, "Wrong isolated launch-fixtures suite root")
        return root
    end
    run_identity(ctx)
    local parent = ordinary_directory(ctx.root, ".data")
    parent = ordinary_directory(parent, "validation")
    parent = ordinary_directory(parent, "verification")
    parent = ordinary_directory(parent, ctx.run_id)
    local leaf = path.filename(ctx.work_dir)
    assert(leaf:match("^[1-9]%d*%-launch%-fixtures$") and ctx.work_dir == path.join(parent, leaf),
           "Wrong launch-fixtures verification root")
    return ordinary_directory(parent, leaf)
end

-- The child retains the active slot. Producer-local tools may use only the
-- nested output directory whose group and ordinal select that exact suite.
function isolated_producer_root(ctx)
    local root = isolated_suite_root(ctx)
    local parent = path.directory(ctx.work_dir)
    local group, ordinal = path.filename(parent), path.filename(ctx.work_dir)
    for _, route in ipairs(producers) do
        if route[1] == group then
            for i = 2, #route do
                if ordinal == tostring(i - 1) and route[i][1] == ctx.name then
                    assert(ctx.scope == "suite" and #ctx.cases == route[i][2]
                           and parent == ordinary_directory(root, group)
                           and ctx.work_dir == ordinary_directory(parent, ordinal),
                           "Wrong isolated fixture producer root")
                    return ctx.work_dir
                end
            end
        end
    end
    raise("Undeclared isolated fixture producer %s", ctx.name)
end

local function read_receipt(data, folder, leaf)
    local file = path.join(folder, leaf)
    assert(os.isfile(file) and not os.islink(file), "Missing or linked fixture receipt " .. file)
    return data.read(file)
end

function inventory(ctx)
    suite_root(ctx)
    local registry = import("tools.pipeline.core.registry", {rootdir=ctx.root, anonymous=true})
    local manifest = registry.read(ctx.suite_dir)
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    assert(#manifest.cases == #producers + #direct, "Unexpected launch-fixtures group count")
    for i, id in ipairs(direct) do
        local row = manifest.cases[#producers + i]
        assert(row.id == id and row.file == "cases/" .. id .. ".json", "Unexpected direct fixture group")
        local spec = data.read(path.join(ctx.suite_dir, row.file))
        assert(spec.id == id and spec.siblings == nil, "Unexpected producers for " .. id)
    end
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
               and data.is_array(rows.performance) and #rows.performance == 59, "Incomplete follow-up transcript")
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
    local parent = ordinary_directory(suite_root(ctx), path.filename(path.directory(work)))
    assert(path.directory(work) == parent and ctx.cancelled() == false, "Wrong nested producer parent")
    assert(not os.exists(work) and not os.islink(work), "Reused producer directory")
    os.mkdir(work)
    assert(os.isdir(work) and not os.islink(work), "Invalid producer directory")
    data.write(path.join(work, "sources.json"), plan.sources)
    local child = registry.copy(ctx)
    child.name, child.suite_dir, child.coordinator = plan.name, plan.suite_dir, plan.coordinator
    child.cases, child.scope, child.work_dir = registry.copy(plan.cases), plan.scope, work
    child.inputs, child.on_case = native[plan.name] and registry.copy(ctx.inputs) or {}, nil
    local verdict
    if ctx.slot then
        isolated_producer_root(child)
        verdict = ctx.slot_driver.invoke_fixture(ctx, child)
    else
        verdict = runner.invoke(child)
    end
    assert(ctx.cancelled() == false, "cancelled after " .. plan.name)
    parent = ordinary_directory(suite_root(ctx), path.filename(path.directory(work)))
    assert(work == ordinary_directory(parent, path.filename(work)), "Wrong nested producer root " .. plan.name)
    for i, row in ipairs(verdict.cases) do
        assert(row.id == plan.cases[i].id and row.file == plan.cases[i].file,
               plan.name .. " returned an out-of-order verdict at " .. i)
    end
    data.write(path.join(work, "verdict.json"), verdict)
    return verdict
end

local function receipt(ctx, data, plan, row, expected)
    local name, id = plan.name, row.id
    local file = path.join(plan.suite_dir, row.file)
    local spec = data.read(file)
    local rendering = name:match("^rendering%-")
    local parent = rendering and ordinary_directory(plan.work_dir, "rendering") or plan.work_dir
    local folder = ordinary_directory(parent, id)
    assert(spec.id == id, name .. "/" .. id .. " invalid case evidence")
    local result = read_receipt(data, folder, rendering and "result.json" or "verification.json")
    assert(result.suite == name and result.scope == "suite" and result.id == id
           and result.file == row.file and result.result == "pass", name .. "/" .. id .. " missing pass")
    if rendering then
        local json = import("core.base.json", {anonymous=true})
        assert(result.source == spec.source
               and result.evidence ~= nil and result.evidence ~= json.purenull and result.evidence ~= false
               and result.caseSha256 == hash.sha256(file):upper(), name .. "/" .. id .. " missing native evidence")
    else
        assert(result.run == ctx.run_id, name .. "/" .. id .. " wrong verification run")
    end
    if name:match("^gameplay%-") then
        local input = read_receipt(data, folder, "gameplay-input.json")
        assert(input.suite == name and input.scope == "suite" and input.id == id and input.file == row.file
               and input.sha256 == hash.sha256(file), name .. "/" .. id .. " mismatched fixture evidence")
        if name == "gameplay-observations" or name == "gameplay-impairment" then
            local simulation = read_receipt(data, folder, "simulation.json")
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
            local movement = read_receipt(data, folder, "movement.json")
            assert(movement.id == id and movement.kind == "offline-fixture" and movement.result == spec.expect,
                   name .. "/" .. id .. " mismatched movement evidence")
            if id == "early-movement-executed-bytes" then
                assert(spec.mode == "executed-bytes" and spec.expect == "pass" and movement.mode == nil
                       and type(expected.controls) == "number" and movement.controls == expected.controls,
                       name .. "/" .. id .. " mismatched executed-byte controls")
            else
                assert(movement.mode == spec.mode, name .. "/" .. id .. " mismatched movement mode")
            end
        elseif name == "gameplay-rejoin" then
            local observed = read_receipt(data, folder, "observed.json")
            assert(observed.suite == name and observed.id == id and observed.layer == "offline-replay"
                   and observed.observed == spec.expect, name .. "/" .. id .. " missing replay observation")
            if spec.mode == "reader-contract" then
                assert(observed.reader == "lua-rejoin-contract", "Wrong rejoin reader provenance for " .. id)
            end
        end
    end
    return spec, folder
end

-- PK39 belongs to Gameplay. Consume its original pinned bytes in the case
-- directory, never a fresh serialization of a locally re-created fixture.
local function bridge(ctx, data, folder, label)
    local dir = path.join(ctx.root, "tools/pipeline/domains/gameplay/plan")
    local m = import("materialize", {rootdir=dir, anonymous=true})
    local observed = read_receipt(data, folder, "observed.json")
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
           and data.is_object(original.Expected) and original.Expected.Scope == "windows-live"
           and m.same(original.Expected.Samples, data.read(path.join(dir, "../compare/checkpoints.json"))),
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
    local kind = index <= 22 and "evidence" or index <= 24 and "plan" or index <= 32 and "dispatch"
                 or index <= 40 and "receipt" or "reader-contract"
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
    elseif kind == "reader-contract" then
        assert(actual.expect == "pass" and type(expected.check) == "string" and actual.check == expected.check,
               "Wrong rejoin reader contract for " .. actual.id)
        table.insert(report.readerContracts, actual.id)
    elseif kind == "evidence" then
        assert(actual.expect and actual.expect ~= "pass", "Missing rejoin refusal for " .. actual.id)
    end
end

local function collect(ctx, report, plan, verdict, expected, data, labels)
    local name = plan.name
    for index, row in ipairs(verdict.cases) do
        local wanted = expected.rows[index]
        local spec, folder = receipt(ctx, data, plan, row, wanted)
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
                or row.id == "unrecorded-subject"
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
                -- WS-099's product-reader case has no line in the original transcript.
                assert((not wanted.supplemental or row.id == "foreign-full-application-header")
                       and spec.expect and spec.expect == wanted.expect,
                       "Full plan verdict differs for " .. row.id)
                if row.id == "closed-review-preserves-script-pins" then label = bridge(ctx, data, folder, label) end
            elseif name == "gameplay-d29" then
                local suffix = row.id:gsub("^full%-display", "FullDisplay"):gsub("^addon%-denial", "AddonDenial")
                assert(label == "PASS d29-" .. suffix, "D29 row differs for " .. row.id)
            else
                assert(spec.label == label, "Rendering transcript differs for " .. row.id)
            end
            if not wanted.supplemental then table.insert(report.rows, label) end
        end
    end
    if name == "rendering-performance" then
        table.insert(report.rows, "Performance fixture: " .. #verdict.cases .. "/29 cases passed.")
    elseif name == "launch-pins" then
        table.insert(report.rows, "Live pin fixture cases passed: " .. plan.work_dir)
    end
    table.insert(report.siblings, {name=name, work=path.filename(plan.work_dir), completed=#verdict.cases})
end

function check(ctx, row, spec, case_dir)
    local root = suite_root(ctx)
    assert(case_dir == ordinary_directory(root, row.id), "Wrong launch-fixtures case root")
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
        report.plans, report.readerContracts = data.array(), data.array()
    end
    for i, plan in ipairs(plans) do
        local verdict = invoke(ctx, plan, runner, registry, data, sources)
        collect(ctx, report, plan, verdict, spec.siblings[i], data, labels)
    end
    for _, plan in ipairs(plans) do sources.check(ctx, plan, plan.sources, "after nested dispatch") end
    local counts = {["graph-row-order"]=14, ["compare-row-order"]=20, ["observations-and-projection-rows"]=88,
                    ["trace-verdicts"]=0, ["performance-and-h11-rows"]=60, ["impairment-row-order"]=16,
                    ["pins-run-summary"]=1, ["rejoin-plans-and-receipts"]=10}
    assert(#report.rows == counts[row.id], "Incomplete fixture transcript for " .. row.id)
    if row.id == "observations-and-projection-rows" or row.id == "trace-verdicts" then
        local observation = row.id == "observations-and-projection-rows"
        assert(#report.positive == (observation and 2 or 7) and #report.negative == (observation and 14 or 49),
               "Incomplete structured fixture verdict for " .. row.id)
    elseif row.id == "rejoin-plans-and-receipts" then
        assert(#report.readerContracts == 4, "Incomplete rejoin reader contracts")
    end
    assert(case_dir == ordinary_directory(suite_root(ctx), row.id) and ctx.cancelled() == false,
           "Fixture case root or lease changed")
    return report
end
