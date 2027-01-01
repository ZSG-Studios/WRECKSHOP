local function label(ctx, spec)
    return ctx.name .. "/" .. spec.id .. " [" .. spec.file .. "]"
end

local function begin_case(state, spec)
    local ctx = state.ctx
    state.active = label(ctx, spec)
    assert(not ctx.cancelled(), "cancelled before case")
    local dir = path.join(state.directory, spec.id)
    state.common.write_json(path.join(dir, "started.json"), {suite = ctx.name, scope = ctx.scope,
        id = spec.id, file = spec.file, code = spec.code, source = spec.source, result = "incomplete"})
    return dir
end

local function passed(state, spec, evidence)
    local ctx, common = state.ctx, state.common
    state.active = label(ctx, spec)
    assert(not ctx.cancelled(), "cancelled before recording case")
    assert(type(evidence) == "table" and not table.empty(evidence) and not state.rows[spec.id], "missing or repeated proof")
    local file = path.join(state.directory, spec.id, "result.json")
    common.write_json(file, {suite = ctx.name, scope = ctx.scope, code = spec.code, id = spec.id,
        file = spec.file, source = spec.source, result = "pass", evidence = evidence})
    local artifacts = state.record.build.artifacts
    artifacts[path.relative(file, ctx.work_dir)] = common.sha256(file)
    state.record.cases[spec.code] = "pass"
    local row = {id = spec.id, file = spec.file, result = "pass"}
    state.rows[spec.id] = row
    -- The split Rust harnesses finish out of manifest order. Release only
    -- contiguous observations to the master and retain every raw case locally.
    while state.plan[state.next] and state.rows[state.plan[state.next].id] do
        if ctx.on_case then ctx.on_case(state.rows[state.plan[state.next].id]) end
        state.next = state.next + 1
    end
end

local function native(state, plan, profile)
    local ctx, common = state.ctx, state.common
    local batch, selected = {}, {}
    for _, spec in ipairs(plan) do
        if spec.profile == profile then
            begin_case(state, spec)
            table.insert(batch, {id = spec.id, file = spec.file, filter = spec.filter, source = spec.source})
            selected[spec.id] = spec
        end
    end
    state.active = ctx.name .. "/" .. profile .. " [rust.lua]"
    local rows = state.load("rust").run_batch(ctx, batch, profile)
    assert(#rows == #batch, "missing Rust world verdict")
    for _, row in ipairs(rows) do
        local spec = selected[row.id]
        assert(spec and row.result == "pass" and row.file == spec.file, "unexpected Rust world verdict")
        state.active = label(ctx, spec)
        selected[row.id] = nil
        local file = path.join(ctx.work_dir, "rust-" .. profile, spec.id, "result.json")
        local observed = common.read_json(file)
        assert(observed.id == spec.id and observed.file == spec.file and observed.result == "pass" and
               observed.filter == spec.filter and observed.source == spec.source and
               observed.sha256 == common.sha256(path.join(ctx.root, spec.source)) and
               type(observed.harness) == "string" and path.is_absolute(observed.harness) and
               common.sha256(observed.harness) == observed.harness_sha256,
               "wrong native observation " .. spec.source)
        state.record.build.harnesses[observed.harness] = observed.harness_sha256
        state.record.build.artifacts[path.relative(file, ctx.work_dir)] = common.sha256(file)
        passed(state, spec, observed)
    end
    assert(table.empty(selected), "unobserved native world rule")
end

local function execute(state, plan, all)
    local ctx, record, common = state.ctx, state.record, state.common
    local profiles = {}
    for _, spec in ipairs(plan) do
        if spec.profile then
            if not profiles[spec.profile] then
                native(state, plan, spec.profile)
                profiles[spec.profile] = true
            end
        else
            local dir = begin_case(state, spec)
            local evidence
            if spec.package then
                evidence = state.load("world_graph").check(ctx, common, spec, record.inputs)
            elseif spec.controls then
                evidence = state.receipt.controls(ctx, common, spec, dir, all)
                for name, digest in pairs(evidence) do
                    local file = path.join(dir, "n5-" .. name, "result.json")
                    record.build.artifacts[path.relative(file, ctx.work_dir)] = digest
                end
            else
                evidence = state.load("world_probe").check(state, spec)
            end
            passed(state, spec, evidence)
        end
    end
    local ordered = {}
    for _, spec in ipairs(plan) do
        local row = assert(state.rows[spec.id], label(ctx, spec) .. " missing result")
        table.insert(ordered, row)
    end
    return ordered
end

function run(ctx, domain)
    local function load_module(name) return import(name, {rootdir = domain, anonymous = true}) end
    local common, receipt = load_module("common"), load_module("world_receipt")
    local directory = path.join(ctx.work_dir, "world")
    assert(not os.exists(directory) and not os.islink(directory), "preserving previous world evidence")
    local record = {schema = 1, suite = ctx.name, scope = ctx.scope, host = ctx.host, target = ctx.target,
        host_arch = ctx.host_arch, target_arch = ctx.target_arch, run = path.filename(path.directory(ctx.work_dir)),
        started = os.time(), offline = ctx.offline, label = ctx.inputs.RunLabel, keep_runs = ctx.inputs.KeepRuns or 5,
        subject = ctx.scope == "suite" and "game/platform/world" or "game/platform/world-focused",
        diagnostic = ctx.diagnostic == true, result = "incomplete", expected = {}, cases = {}}
    local state = {ctx = ctx, load = load_module, common = common, receipt = receipt, record = record,
        directory = directory, rows = {}, probes = {}, active = "native-world [suite.json]"}
    -- The master selected these IDs before any tool lookup or manifest read.
    -- A refusal at either boundary must still identify all requested cases.
    for _, row in ipairs(ctx.cases) do
        local number = row.id:match("^([a-z0-9]+)%-")
        table.insert(record.expected, number and ("0A-" .. number:upper()) or row.id)
    end
    common.write_json(path.join(directory, "started.json"), record)
    local rows, failure
    try {
        function ()
            local host = common.host(ctx)
            state.backend = import("backlog-world", {
                rootdir = path.join(ctx.root, "tools/pipeline/backends", host.host), anonymous = true
            })
            local inputs = load_module("world_inputs")
            local plan, all = load_module("world_plan").select_cases(ctx, common, state.backend)
            state.plan, state.next = plan, 1
            for i, spec in ipairs(plan) do
                assert(record.expected[i] == spec.code, "changed world selection " .. spec.id)
            end
            record.inputPaths, record.inputs = inputs.capture(ctx, common)
            if ctx.scope == "case" then record.focused = {caseId = plan[1].id, code = plan[1].code} end
            record.build = inputs.tools(ctx, common, state.backend)
            common.write_json(path.join(directory, "request.json"), record)
            local function complete()
                rows = execute(state, plan, all)
                state.active = "native-world [world receipt]"
                inputs.confirm(ctx, common, record)
                assert(state.next == #plan + 1, "incomplete world observations")
                assert(not ctx.cancelled(), "cancelled before world completion")
                record.finished = os.time()
                receipt.complete(common, path.join(directory, "result.json"), record)
            end
            -- Keep each selected mutable test image owned through the outer
            -- receipt, beyond the native harness's per-case receipt boundary.
            local selected = {}
            for _, spec in ipairs(plan) do
                if spec.profile then selected[spec.profile] = true end
            end
            local files = common.build_env(ctx).files
            local target = path.join(ctx.root, ".data/build/native-tests", record.build.triple)
            local function locked(profile, action)
                if not selected[profile] then return action() end
                state.active = "native-world/" .. profile .. " [receipt ownership]"
                return files.exclusive(path.join(target, profile, "world-receipt.lock"), action)
            end
            locked("world-lib", function()
                locked("world-integration", complete)
            end)
        end,
        catch {function (err) failure = state.active .. " " .. tostring(err) end}
    }
    if failure then
        local status = ctx.cancelled() and "cancelled" or "fail"
        receipt.partial(common, path.join(directory, "partial.json"), record, status, failure)
        local result = path.join(directory, "result.json")
        if not os.exists(result) and not os.islink(result) then common.write_json(result, record) end
        raise("%s", failure)
    end
    return {suite = ctx.name, scope = ctx.scope, result = "pass", cases = rows}
end
