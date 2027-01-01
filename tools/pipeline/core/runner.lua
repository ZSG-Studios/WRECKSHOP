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

-- A case can request a retry only after its own setup and before reporting an
-- actual failed assertion. Thrown setup or cleanup errors remain unclassified.
function assertion_failure(message)
    assert(type(message) == "string" and message:match("%S"), "Missing asserted failure reason")
    return {result="fail", kind="case-assertion", message=message}
end

function is_assertion_failure(value)
    return data.is_object(value) and value.result == "fail" and value.kind == "case-assertion" and
           type(value.message) == "string" and value.message:match("%S") ~= nil
end

function run_cases(ctx, check)
    local completed, by_id = {}, {}
    local initial = registry.copy(ctx.inputs)
    for _, row in ipairs(ctx.cases) do by_id[row.id] = row end
    local ordered = ctx.case_order or ctx.cases
    if ctx.on_case_mode then ctx.on_case_mode() end
    for _, key in ipairs(ordered) do
        local row = ctx.case_order and assert(by_id[key], "Unknown ordered case") or key
        local label = ctx.name .. "/" .. row.id
        local file = path.join(ctx.suite_dir, row.file)
        if stopped(ctx) then raise("Verification cancelled before %s [%s]", label, file) end
        if ctx.reuse_cases and ctx.reuse_cases[row.id] then
            -- A reused verdict is a reference. No new case directory, start, or
            -- observation is recorded for it.
            completed[row.id] = {id=row.id, file=row.file, result="pass"}
        else
            if ctx.on_case_begin then ctx.on_case_begin(row) end
            local dir = fresh(ctx.work_dir, row.id)
            local failure, withdrawn, retryable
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
                    if outcome.n == 1 and is_assertion_failure(outcome[1]) then
                        if ctx.on_case_verified then ctx.on_case_verified(row) end
                        if stopped(ctx) then raise("Verification cancelled during %s", label) end
                        failure, retryable = outcome[1].message, true
                    else
                        if outcome.n ~= 1 or outcome[1] ~= true then raise("Expected one true case result for %s", label) end
                        if ctx.on_case_verified then ctx.on_case_verified(row) end
                    end
                end,
                catch {function(err) failure = tostring(err) end}
            }
            if withdrawn then raise("Verification cancelled before %s [%s]", label, file) end
            local record = {suite=ctx.name, scope=ctx.scope, run=ctx.run_id,
                            id=row.id, file=row.file, result=failure and "fail" or "pass",
                        failureKind=retryable and "case-assertion" or nil}
            local saved = record
            if ctx.diagnostic then
                saved = registry.copy(record)
                saved.diagnostic = true
            end
            local receipt = path.join(dir, "verification.json")
            data.write(receipt, saved)
            if failure then
                if retryable and ctx.on_retriable_failure then ctx.on_retriable_failure(row, receipt) end
                raise("%s [%s] %s", label, file, failure)
            end
            if ctx.on_case_receipt then ctx.on_case_receipt(row, receipt) end
            completed[row.id] = record
            if ctx.on_case then ctx.on_case(registry.copy(record)) end
        end
    end
    ctx.inputs = initial
    local cases = data.array()
    for _, row in ipairs(ctx.cases) do cases[#cases + 1] = assert(completed[row.id], "Case did not complete") end
    return {suite=ctx.name, scope=ctx.scope, result="pass", cases=cases}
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
    local case_resume = ctx.scope == "suite" and type(module.resume_cases) == "function" and
                        module.resume_cases() == true
    if ctx.reuse_cases or ctx.case_order then
        assert(case_resume, "This suite has no reviewed per-case resume hook")
    end
    if producer then producer() end
    if ctx.on_case_mode and ctx.scope == "suite" and not case_resume then
        ctx.on_case_mode, ctx.on_case_begin, ctx.on_case_verified = nil,nil,nil
        ctx.on_case_receipt, ctx.on_retriable_failure = nil,nil
    end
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

-- Keep the public plan order immutable while dispatch may prioritize a
-- previously failed or invalid selection. Validate the module's narrow return.
local function resume_order(plans, proposed)
    local order, seen = data.array(), {}
    if proposed then assert(data.is_array(proposed) and #proposed == #plans, "Invalid resume selection order") end
    for i = 1, #plans do
        local index = proposed and proposed[i] or i
        assert(type(index) == "number" and plans[index] and not seen[index], "Invalid resume selection index")
        order[i], seen[index] = index, true
    end
    return order
end

local function case_order(plan, priority, reused)
    local planned, result, seen = {}, data.array(), {}
    for _, row in ipairs(plan.cases) do planned[row.id] = true end
    if priority then
        assert(data.is_array(priority), "Invalid resume case priority")
        for _, id in ipairs(priority) do
            assert(planned[id] and not seen[id] and not reused[id], "Invalid resume case ID")
            result[#result + 1], seen[id] = id, true
        end
    end
    for _, row in ipairs(plan.cases) do
        if not seen[row.id] then result[#result + 1] = row.id end
    end
    return result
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
    local entries, selectors = data.array(), data.array()
    local bind_native = false
    if not options.diagnostic and options.host == "windows" and options.target == "windows" and
       options.host_arch == "x86_64" and options.target_arch == "x86_64" then
        for _, plan in ipairs(plans) do
            if plan.name == "native-rust-server" and plan.scope == "case" then bind_native = true end
        end
    end
    if bind_native then
        options = table.copy(options)
        options.native_resume_cohort = sources.native_resume_cohort(options)
    end
    for _, plan in ipairs(plans) do
        local graph, per_case = sources.capture(options, plan), data.array()
        local split = plan.scope == "suite" and (plan.name == "launch-terminal" or plan.name == "verification-contract")
        for _, row in ipairs(plan.cases) do
            per_case[#per_case + 1] = {id=row.id, file=row.file,
                                     sources=split and sources.capture_case(options, plan, row) or graph}
        end
        selectors[#selectors + 1] = plan.selector or plan.name
        table.insert(entries, {
            run=path.filename(out), selection=#entries+1, suite=plan.name, scope=plan.scope, selector=plan.selector,
            diagnostic=options.diagnostic == true or nil,
            requested=ids(plan.cases), result="unstarted",
            completed=data.array(), observed=data.array(), sources=graph, resumeCases=per_case,
            resumeCasesMode=split and "case" or "selection"
        })
    end
    local record = {
        schema=1, run=path.filename(out), route=options.route or "test-batch", result="incomplete",
        host=options.host, target=options.target, host_arch=options.host_arch, target_arch=options.target_arch,
        offline=true, startedUtc=timestamp(), selections=entries, diagnostic=options.diagnostic == true,
        label=options.label, keep=options.keep, inputFileSha256=options.input_digest,
        compactRolePublicationSha256=options.compact_role_publication_sha256,
        resumeIdentity={selectors=selectors, effectiveInputs={suites=registry.copy(options.inputs),
                        inputFileSha256=options.input_digest, compactRolePublicationSha256=options.compact_role_publication_sha256,
                        label=options.label, keep=options.keep}}
    }
    local resume, decision
    if options.resume_from then
        assert(not options.diagnostic and not options.slot and not options.slot_fixture and not options.data_root,
               "Resume requires primary ordinary verification")
        assert(record.route == "test-batch" or record.route == "test-case" or record.route == "test-suite",
               "Resume requires a registered test route")
        for _, plan in ipairs(plans) do assert(plan.scope ~= "role", "Cannot resume a role invocation") end
        resume = import("verification_resume", {rootdir=here, anonymous=true})
        decision = resume.prepare(options, plans, record)
        assert(type(decision) == "table" and data.is_object(decision.origin) and
               decision.origin.run == options.resume_from and type(decision.reuse) == "table",
               "Invalid verification resume decision")
        record.resumeOrigin = registry.copy(decision.origin)
    end
    local order = resume_order(plans, decision and decision.order)
    if decision then record.dispatchOrder = order end
    data.write(path.join(out, "plan.json"), record)
    record.dispatched = data.array()
    local current, failure, cancelled
    local last_finished = record.startedUtc
    local function stop()
        if not cancelled then cancelled = stopped(options) or os.exists(path.join(out, "CANCEL")) == true end
        return cancelled
    end
    try {
        function()
            -- Seal already-proven whole selections before any retry can fail again.
            -- That preserves their custody in a subsequent failed successor.
            if decision then
                for index, plan in ipairs(plans) do
                    if stop() then raise("Verification cancelled before reusing selection %d", index) end
                    local entry, reused = entries[index], decision.reuse[index] or {}
                    local linked, proofs = data.array(), data.array()
                    for _, row in ipairs(plan.cases) do
                        if reused[row.id] then
                            linked[#linked + 1], proofs[#proofs + 1] = row.id, registry.copy(reused[row.id])
                        end
                    end
                    if #linked == #plan.cases then
                        sources.check(options, plan, entry.sources, "before reuse")
                        entry.result, entry.disposition = "pass", "reused"
                        entry.completed, entry.reused, entry.caseProofs = ids(plan.cases),linked,proofs
                        entry.reusedUtc = timestamp()
                        assert(entry.reusedUtc >= last_finished, "Verification clock moved backwards during reuse")
                        last_finished = entry.reusedUtc
                        data.write(path.join(out, "selection-" .. index .. ".json"), entry)
                        print("reused %s %s (%d/%d)", entry.scope, plan.selector or plan.name, #linked, #plan.cases)
                    end
                end
            end
            for _, index in ipairs(order) do
                local plan, entry = plans[index], entries[index]
                if entry.disposition ~= "reused" then
                    local label = plan.selector or plan.name
                    current = index
                    if stop() then raise("Verification cancelled before %s", label) end
                    sources.check(options, plan, entry.sources, "before dispatch")
                    if stop() then raise("Verification cancelled before %s", label) end
                    local reused = decision and decision.reuse[index] or {}
                    local priority = decision and decision.retry and decision.retry[index]
                    if priority and #priority == 0 then priority = nil end
                    assert(data.is_object(reused), "Invalid resume case reference map")
                    local linked, proofs = data.array(), data.array()
                    for _, row in ipairs(plan.cases) do
                        if reused[row.id] then
                            linked[#linked + 1], proofs[#proofs + 1] = row.id, registry.copy(reused[row.id])
                        end
                    end
                    local reuse_count = #linked
                    if reuse_count > 0 then entry.reused, entry.caseProofs = linked,proofs end
                    local dir = fresh(out, tostring(index) .. "-" .. plan.name)
                    local function mark_start()
                        local started = timestamp()
                        assert(started >= last_finished, "Verification clock moved backwards before " .. label)
                        entry.startedUtc, entry.work = started, path.filename(dir)
                        table.insert(record.dispatched, index)
                    end
                    local position, observed = {}, {}
                    for i, row in ipairs(plan.cases) do position[row.id] = i end
                    local function observe(row)
                        local expected = entry.caseMode == "runner" and position[row.id] or #entry.observed + 1
                        if not expected or observed[row.id] or reused[row.id] or
                           not registry.matches_case(plan, expected, row, record.run, true) then
                            raise("Conflicting or duplicate progress for %s", label)
                        end
                        observed[row.id] = true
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
                    if decision and plan.scope == "suite" and entry.resumeCasesMode == "case" and (reuse_count > 0 or priority) then
                        ctx.reuse_cases = reused
                        ctx.case_order = case_order(plan, priority, reused)
                    end
                    if not record.diagnostic and plan.name == "native-rust-server" and plan.scope == "case" and
                       options.host == "windows" and options.target == "windows" and options.host_arch == "x86_64" and
                       options.target_arch == "x86_64" then
                        local descriptor = data.read(path.join(plan.suite_dir,plan.cases[1].file))
                        assert(type(descriptor.filter) == "string" and descriptor.filter:match("^[%w_:]+$"),
                               "Invalid native assertion selector")
                        ctx.native_case_assertion = {filter=descriptor.filter}
                    end
                    if not record.diagnostic then
                        ctx.on_case_mode = function()
                            entry.caseMode = "runner"
                            entry.caseProofs = entry.caseProofs or data.array()
                        end
                        ctx.on_case_begin = function(row)
                            entry.currentCase = {id=row.id, file=row.file}
                            -- A case-scoped plan already records the same graph.
                            if entry.resumeCasesMode == "case" then
                                sources.check(options, sources.case_plan(plan, row),
                                              entry.resumeCases[position[row.id]].sources, "before case")
                            end
                        end
                        ctx.on_case_verified = function(row)
                            if entry.resumeCasesMode == "case" then
                                sources.check(options, sources.case_plan(plan, row),
                                              entry.resumeCases[position[row.id]].sources, "during case")
                            else
                                sources.check(options, plan, entry.sources, "during case")
                            end
                        end
                        ctx.on_case_receipt = function(row, file)
                            assert(os.isfile(file) and not os.islink(file), "Missing passing case receipt")
                            entry.caseProofs[#entry.caseProofs + 1] = {
                                id=row.id, run=record.run, selection=index,
                                path=path.relative(file, out):gsub("\\", "/"), sha256=hash.sha256(file):upper()}
                            entry.currentCase = nil
                        end
                        ctx.on_retriable_failure = function(row, file)
                            assert(entry.currentCase and entry.currentCase.id == row.id and
                                   os.isfile(file) and not os.islink(file), "Invalid retriable case receipt")
                            entry.assertionFailure = {kind="case-failed", selection=index, caseId=row.id,
                                                      receiptSha256=hash.sha256(file):upper()}
                        end
                    end
                    if plan.name == "launch-trial-rust" then ctx.inputs.Offline = true end
                    local result = invoke(ctx, mark_start)
                    if stop() then raise("Verification cancelled during %s", label) end
                    sources.check(options, plan, entry.sources, "while running")
                    registry.validate(plan, result, record.run)
                    if not record.diagnostic and plan.name == "native-rust-server" and plan.scope == "case"
                       and options.host == "windows" and options.host_arch == "x86_64" and options.target_arch == "x86_64" then
                        local native = import("verification_resume", {rootdir=here, anonymous=true})
                        entry.caseProofs = data.array({native.native_case_proof(options.root,record.run,entry.selection,
                                                            plan,plan.cases[1],entry.sources,"pass")})
                    end
                    if #entry.observed > 0 and #entry.observed + reuse_count ~= #plan.cases then
                        raise("Incomplete progress stream for %s", label)
                    end
                    entry.finishedUtc = timestamp()
                    assert(entry.finishedUtc >= entry.startedUtc, "Verification clock moved backwards during " .. label)
                    last_finished = entry.finishedUtc
                    if stop() then raise("Verification cancelled before committing %s", label) end
                    if plan.name == "rendering-foundry" then
                        -- WS-183: the run master binds the native result by hash.
                        local native = path.join(dir, "foundry", "result.json")
                        assert(os.isfile(native) and not os.islink(native), "Missing or linked native result " .. native)
                        entry.nativeResult = {path=entry.work .. "/foundry/result.json", sha256=hash.sha256(native):upper()}
                    end
                    entry.completed = ids(result.cases)
                    if entry.caseProofs then
                        table.sort(entry.caseProofs,function(a,b) return position[a.id] < position[b.id] end)
                    end
                    entry.result = record.diagnostic and "diagnostic" or "pass"
                    data.write(path.join(out, "selection-" .. index .. ".json"), entry)
                    current = nil
                    print("%s %s %s (%d/%d)", entry.result, entry.scope, label, #entry.completed, #entry.requested)
                end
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
            if bind_native then
                assert(sources.native_resume_cohort(options) == options.native_resume_cohort,
                       "Native server harness inputs changed before completion")
            end
            if decision then assert(resume.confirm(options, plans, record, decision) == true, "Original resume proof changed") end
            if stop() then raise("Verification cancelled before completion") end
            record.finishedUtc = timestamp()
            assert(record.finishedUtc >= last_finished, "Verification clock moved backwards before completion")
            record.result = record.diagnostic and "diagnostic" or "pass"
        end,
        catch {function(err) failure = tostring(err) end}
    }
    if failure then
        stop()
        record.result = cancelled and "cancelled" or "fail"
        local stable_native = true
        if bind_native and not cancelled then
            stable_native = false
            try {
                function() stable_native = sources.native_resume_cohort(options) == options.native_resume_cohort end,
                catch {function() end}
            }
        end
        if current then
            local entry, plan = entries[current], plans[current]
            record.failure = {selection=current, selector=plan.selector, phase=entry.startedUtc and "dispatch" or "prepare",
                              case=entry.currentCase and entry.currentCase.id}
            if not cancelled and not record.diagnostic and stable_native then
                record.resumeFailure = entry.assertionFailure
                if stable_native and not record.resumeFailure and entry.work and plan.name == "native-rust-server" and plan.scope == "case" and
                   options.host == "windows" and options.target == "windows" and options.host_arch == "x86_64" and
                   options.target_arch == "x86_64" then
                    try {
                        function()
                            local case = plan.cases[1]
                            local cleanup = path.join(out,entry.work,"native-logs/rust-server/resume-cleanup.json")
                            if not os.isfile(cleanup) or os.islink(cleanup) then return end
                            local native = import("verification_resume", {rootdir=here, anonymous=true})
                            local proof = native.native_case_proof(options.root,record.run,entry.selection,
                                                                  plan,case,entry.sources,"fail")
                            record.resumeFailure = {kind="case-failed",selection=entry.selection,caseId=case.id,
                                                    receiptSha256=proof.sha256,proof=proof}
                        end,
                        catch {function(proof_error) entry.nativeFailureReceiptError = tostring(proof_error) end}
                    }
                end
            end
            local file = plan.scope == "case" and plan.cases[1].file or plan.coordinator
            failure = (plan.selector or plan.name) .. " [" .. path.join(plan.suite_dir, file) .. "] " .. failure
            if entry.startedUtc then
                entry.result, entry.finishedUtc = record.result, timestamp()
                -- A success-receipt write can fail after completions were assigned.
                -- Preserve case observations without crediting an unpublished selection.
                entry.completed = data.array()
                if entry.caseProofs then
                    local positions = {}
                    for index, id in ipairs(entry.requested) do positions[id] = index end
                    table.sort(entry.caseProofs,function(a,b) return positions[a.id] < positions[b.id] end)
                end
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
    if failure then record.error = failure end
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
