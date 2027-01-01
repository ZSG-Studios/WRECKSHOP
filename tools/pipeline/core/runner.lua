-- Test orchestration is local to the selected checkout and invocation.
local here = os.scriptdir()
local registry = import("registry", {rootdir = here, anonymous = true})
local data = import("data", {rootdir = here, anonymous = true})
local sources = import("verification_sources", {rootdir = here, anonymous = true})

local function fresh(parent, id)
    local dir = path.join(parent, id)
    if os.exists(dir) or os.islink(dir) then raise("Refusing reused verification directory %s", dir) end
    os.mkdir(dir)
    if not os.isdir(dir) or os.islink(dir) then raise("Invalid verification directory %s", dir) end
    return dir
end

local function stopped(ctx)
    if type(ctx.cancelled) ~= "function" then raise("Missing cancellation signal") end
    local stop = ctx.cancelled()
    if type(stop) ~= "boolean" then raise("Unknown cancellation state") end
    return stop
end

function run_cases(ctx, check)
    local completed = data.array()
    local initial = registry.copy(ctx.inputs)
    for _, row in ipairs(ctx.cases) do
        local label = ctx.name .. "/" .. row.id
        local file = path.join(ctx.suite_dir, row.file)
        if stopped(ctx) then raise("Verification cancelled before %s [%s]", label, file) end
        local dir = fresh(ctx.work_dir, row.id)
        local failure, withdrawn
        ctx.inputs = registry.copy(initial)
        try {
            function()
                if os.islink(file) or not os.isfile(file) then raise("Missing registered source") end
                local selected = registry.copy(row)
                withdrawn = stopped(ctx)
                if withdrawn then return end
                local outcome
                if ctx.slot and ctx.name == "launch-fixtures" then
                    outcome = table.pack(ctx.slot_driver.fixture_case(ctx, selected, file, dir, check))
                else
                    outcome = table.pack(check(selected, file, dir))
                end
                if outcome.n ~= 1 or outcome[1] ~= true then raise("Expected one true case result for %s", label) end
            end,
            catch {function(err) failure = tostring(err) end}
        }
        if withdrawn then raise("Verification cancelled before %s [%s]", label, file) end
        local record = {suite=ctx.name, scope=ctx.scope, run=ctx.run_id,
                        id=row.id, file=row.file, result=failure and "fail" or "pass"}
        -- Preserve the local outcome. Only the persisted evidence carries the capture flag.
        local saved = record
        if ctx.diagnostic then
            saved = registry.copy(record)
            saved.diagnostic = true
        end
        data.write(path.join(dir, "verification.json"), saved)
        if failure then raise("%s [%s] %s", label, file, failure) end
        table.insert(completed, record)
        if ctx.on_case then ctx.on_case(registry.copy(record)) end
    end
    ctx.inputs = initial
    return {suite=ctx.name, scope=ctx.scope, result="pass", cases=completed}
end

local function dispatch(ctx, on_start, producer, pins)
    local plan = {name=ctx.name, scope=ctx.scope, cases=registry.copy(ctx.cases)}
    local run_id = ctx.run_id
    local file = path.join(ctx.suite_dir, "run.lua")
    if ctx.coordinator ~= "run.lua" or os.islink(file) or not os.isfile(file) then
        raise("Invalid coordinator %s [%s]", ctx.name, file)
    end
    if stopped(ctx) then raise("Verification cancelled before %s", ctx.name) end
    if ctx.slot then assert(ctx.scope == "suite", "Expected isolated validation suite") end
    local function begin()
        if stopped(ctx) then raise("Verification cancelled before %s", ctx.name) end
        if on_start then on_start() end
    end
    if ctx.scope == "role" then
        local commands = import("commands", {rootdir=here, anonymous=true})
        begin()
        local verdict = commands.run_role(ctx)
        registry.validate(plan, verdict, run_id)
        return verdict
    end
    local isolated, complete
    if ctx.slot then
        assert(ctx.slot_driver and ctx.slot_driver.isolated and ctx.data_root and ctx.scope == "suite",
               "Expected isolated validation suite")
        if producer then
            producer()
        elseif ctx.name == "launch-fixtures" then
            local fixtures = import("slot_producers", {rootdir=here, anonymous=true})
            complete = fixtures.bind(ctx, function(child, active, frozen)
                return dispatch(child, nil, active, frozen)
            end)
        else
            local subject = ({layout="workspace/discovery", discovery="workspace/discovery",
                              ["launch-startup"]="experiences/blank/startup"})[ctx.name]
            local run = path.filename(path.directory(ctx.work_dir))
            assert(subject and (not ctx.run_id or ctx.run_id == run) and
                   ctx.work_dir == path.join(ctx.data_root, "testing", subject, run, ctx.name),
                   "Wrong isolated suite or claim")
            ctx.run_id, run_id = run, run
        end
        plan.suite_dir = ctx.suite_dir
        local inventory = data.read(path.join(ctx.root, "tools/tests/expected.json"))
        assert(inventory.RegisteredCounts[plan.name] == #plan.cases, "Incomplete isolated suite")
        if producer then
            sources.check(ctx, plan, pins, "before isolated producer")
            isolated = pins
        else
            isolated = sources.capture(ctx, plan)
        end
        data.write(path.join(ctx.work_dir, "verification-sources.json"),
                   {suite=ctx.name, run=run_id, scope=ctx.scope, sources=isolated})
    end
    local module = import("run", {rootdir=ctx.suite_dir, anonymous=true, nocache=true})
    if type(module.run) ~= "function" then raise("Missing coordinator run(ctx) in %s", file) end
    if producer then producer() end
    begin()
    local result = table.pack(module.run(ctx))
    if result.n ~= 1 then raise("Coordinator %s returned %d values instead of one verdict", file, result.n) end
    registry.validate(plan, result[1], run_id)
    if isolated then
        assert(not stopped(ctx), "Isolated suite cancelled")
        sources.check(ctx, plan, isolated, "during isolated dispatch")
        if producer then producer() end
        if complete then complete() end
    end
    return result[1]
end

function invoke(ctx, on_start)
    return dispatch(ctx, on_start)
end

local function input_tables(options, plans)
    if options.offline ~= true then raise("Registered execution requires offline mode") end
    if not data.is_object(options.inputs) then raise("Expected a suite input object") end
    local selected = {}
    for _, plan in ipairs(plans) do selected[plan.name] = true end
    for key, value in pairs(options.inputs) do
        if not selected[key] or not data.is_object(value) then raise("Unexpected or invalid suite input %s", key) end
        if value.Offline ~= nil and value.Offline ~= true then raise("Offline must be true") end
    end
end

local function timestamp()
    return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

local function ids(rows)
    local result = data.array()
    for _, row in ipairs(rows) do table.insert(result, row.id) end
    return result
end

function execute(options, plans)
    if not data.is_array(plans) or #plans == 0 then raise("Empty verification batch") end
    input_tables(options, plans)
    local out = options.work_dir
    if not path.is_absolute(out) or not os.isdir(out) or os.islink(out) then raise("Expected fresh run directory") end
    local reserved = {"plan.json", "result.json"}
    for index in ipairs(plans) do table.insert(reserved, "selection-" .. index .. ".json") end
    for _, name in ipairs(reserved) do
        local record = path.join(out, name)
        if os.exists(record) or os.islink(record) then
            raise("Refusing reused verification directory %s", out)
        end
    end
    local entries = data.array()
    for _, plan in ipairs(plans) do
        table.insert(entries, {
            run=path.filename(out), selection=#entries+1, suite=plan.name, scope=plan.scope,
            diagnostic=options.diagnostic == true or nil,
            requested=ids(plan.cases), result="unstarted",
            completed=data.array(), observed=data.array(), sources=sources.capture(options, plan)
        })
    end
    local record = {
        schema=1, run=path.filename(out), route=options.route or "test-batch", result="incomplete",
        host=options.host, target=options.target, host_arch=options.host_arch, target_arch=options.target_arch,
        offline=true, startedUtc=timestamp(), selections=entries, diagnostic=options.diagnostic == true,
        label=options.label, keep=options.keep, inputFileSha256=options.input_digest
    }
    data.write(path.join(out, "plan.json"), record)
    local current, failure, cancelled
    local function stop()
        if not cancelled then cancelled = stopped(options) or os.exists(path.join(out, "CANCEL")) == true end
        return cancelled
    end
    try {
        function()
            for index, plan in ipairs(plans) do
                local label = plan.selector or plan.name
                -- Attribute preparation errors without recording a coordinator start.
                current = index
                if stop() then raise("Verification cancelled before %s", label) end
                local entry = entries[index]
                sources.check(options, plan, entry.sources, "before dispatch")
                if stop() then raise("Verification cancelled before %s", label) end
                local dir = fresh(out, tostring(index) .. "-" .. plan.name)
                local function mark_start()
                    local previous = index > 1 and entries[index-1].finishedUtc or record.startedUtc
                    local started = timestamp()
                    assert(started >= previous, "Verification clock moved backwards before " .. label)
                    entry.startedUtc, entry.work = started, path.filename(dir)
                end
                local function observe(row)
                    if not registry.matches_case(plan, #entry.observed + 1, row, record.run, true) then
                        raise("Conflicting or duplicate progress for %s", label)
                    end
                    table.insert(entry.observed, row.id)
                end
                local ctx = {
                    root=options.root, suite_dir=plan.suite_dir, name=plan.name, coordinator=plan.coordinator,
                    run_id=record.run,
                    cases=registry.copy(plan.cases), scope=plan.scope, inputs=registry.copy(options.inputs[plan.name] or {}),
                    host=options.host, target=options.target, host_arch=options.host_arch, target_arch=options.target_arch,
                    arch=options.target_arch, exe_suffix=options.exe_suffix, can_execute=options.can_execute,
                    host_exe_suffix=options.host_exe_suffix, target_exe_suffix=options.target_exe_suffix,
                    work_dir=dir, offline=true, cancelled=stop, diagnostic=record.diagnostic,
                    compact_role_publication_sha256=options.compact_role_publication_sha256,
                    on_case=observe
                }
                if plan.name == "launch-trial-rust" then ctx.inputs.Offline = true end
                local result = invoke(ctx, mark_start)
                if stop() then raise("Verification cancelled during %s", label) end
                sources.check(options, plan, entry.sources, "while running")
                registry.validate(plan, result, record.run)
                if #entry.observed > 0 and #entry.observed ~= #plan.cases then
                    raise("Incomplete progress stream for %s", label)
                end
                entry.finishedUtc = timestamp()
                assert(entry.finishedUtc >= entry.startedUtc, "Verification clock moved backwards during " .. label)
                if stop() then raise("Verification cancelled before committing %s", label) end
                if plan.name == "rendering-foundry" then
                    -- WS-183: the run master binds the native result by hash.
                    local native = path.join(dir, "foundry", "result.json")
                    assert(os.isfile(native) and not os.islink(native), "Missing or linked native result " .. native)
                    entry.nativeResult = {path=entry.work .. "/foundry/result.json", sha256=hash.sha256(native):upper()}
                end
                entry.completed = ids(result.cases)
                entry.result = record.diagnostic and "diagnostic" or "pass"
                data.write(path.join(out, "selection-" .. index .. ".json"), entry)
                current = nil
                print("%s %s %s (%d/%d)", entry.result, entry.scope, label, #entry.completed, #entry.requested)
            end
            for index, plan in ipairs(plans) do
                sources.check(options, plan, entries[index].sources, "after dispatch")
                local native = entries[index].nativeResult
                if native then
                    local file = path.join(out, native.path)
                    assert(os.isfile(file) and not os.islink(file) and hash.sha256(file):upper() == native.sha256,
                        "Native result changed after its hash was recorded: " .. native.path)
                end
            end
            if stop() then raise("Verification cancelled before completion") end
            record.finishedUtc = timestamp()
            assert(record.finishedUtc >= entries[#entries].finishedUtc, "Verification clock moved backwards before completion")
            record.result = record.diagnostic and "diagnostic" or "pass"
        end,
        catch {function(err) failure = tostring(err) end}
    }
    if failure then
        record.result = cancelled and "cancelled" or "fail"
        if current then
            local entry, plan = entries[current], plans[current]
            local file = plan.scope == "case" and plan.cases[1].file or plan.coordinator
            failure = (plan.selector or plan.name) .. " [" .. path.join(plan.suite_dir, file) .. "] " .. failure
            if entry.startedUtc then
                entry.result, entry.finishedUtc = record.result, timestamp()
                -- A success-receipt write can fail after completions were assigned.
                -- Preserve case observations without crediting an unpublished selection.
                entry.completed = data.array()
                if entry.finishedUtc < entry.startedUtc then
                    failure = failure .. " (verification clock moved backwards during failure)"
                end
                local receipt = path.join(out, "selection-" .. current .. ".json")
                try {
                    function() data.write(receipt, entry) end,
                    catch {function(err)
                        record.error = failure
                        entry.receiptError = tostring(err)
                        failure = failure .. "\nUnable to write selection failure receipt: " .. entry.receiptError
                    end}
                }
            end
        end
    end
    record.finishedUtc = record.finishedUtc or timestamp()
    if failure then
        local last = record.startedUtc
        for _, entry in ipairs(entries) do
            if entry.startedUtc and entry.startedUtc > last then last = entry.startedUtc end
            if entry.finishedUtc and entry.finishedUtc > last then last = entry.finishedUtc end
        end
        if record.finishedUtc < last then
            failure = failure .. " (verification clock moved backwards before failure receipt)"
        end
    end
    data.write(path.join(out, "result.json"), record)
    if failure then raise("%s", failure) end
    return record
end

function workspace(root)
    local parent = root
    for _, segment in ipairs({".data", "validation", "verification"}) do
        parent = path.join(parent, segment)
        if os.islink(parent) then raise("Linked output directory %s", parent) end
        if not os.isdir(parent) then os.mkdir(parent) end
    end
    local dir = fresh(parent, hash.uuid4())
    print("Verification records: %s", dir)
    print("Create %s to stop before the next selection or case.", path.join(dir, "CANCEL"))
    return dir
end
