local function _inputs(mode)
    return {alpha = {expected = "alpha", mode = mode}, beta = {expected = "beta", mode = mode}}
end

local function _names(plan)
    local names = {}
    for _, row in ipairs(plan.cases) do table.insert(names, row.id) end
    return names
end

local function _same_sources(f, actual, expected, selector)
    if not f.data.is_array(actual) or not f.data.is_array(expected) or
       #actual == 0 or #actual ~= #expected then
        raise("Missing or mismatched source inventory for " .. selector)
    end
    for i, source in ipairs(actual) do
        if source.path ~= expected[i].path or source.sha256 ~= expected[i].sha256 then
            raise("Different frozen source for " .. selector)
        end
    end
end

local function _records(f, options, plans, spec)
    local initial = f.data.read(path.join(options.work_dir, "plan.json"))
    local final = f.data.read(path.join(options.work_dir, "result.json"))
    if initial.result ~= "incomplete" or initial.run ~= path.filename(options.work_dir) or
       initial.run ~= final.run or final.route ~= "test-batch" or not final.finishedUtc or
       final.result ~= spec.overall or #initial.selections ~= #plans or
       #final.selections ~= #plans or #spec.states ~= #plans then
        raise("Missing or mismatched batch records")
    end
    for i, plan in ipairs(plans) do
        local planned, entry = initial.selections[i], final.selections[i]
        local state = spec.states[i]
        if planned.result ~= "unstarted" or planned.run ~= initial.run or planned.selection ~= i or
           planned.suite ~= plan.name or planned.scope ~= plan.scope or
           planned.startedUtc or planned.finishedUtc or planned.work or
           entry.run ~= final.run or entry.selection ~= i or entry.suite ~= plan.name or
           entry.scope ~= plan.scope or entry.result ~= state then
            raise("Selection status or scope differs at " .. plan.selector)
        end
        local cases = _names(plan)
        _same_sources(f, entry.sources, planned.sources, plan.selector)
        f.fixtures.equal_list(planned.requested, cases, "planned cases for " .. plan.selector)
        f.fixtures.equal_list(planned.observed, {}, "plan progress for " .. plan.selector)
        f.fixtures.equal_list(planned.completed, {}, "plan completions for " .. plan.selector)
        f.fixtures.equal_list(entry.requested, cases, "requested cases for " .. plan.selector)
        f.fixtures.equal_list(entry.completed, state == "pass" and cases or {}, "completed cases for " .. plan.selector)
        local record = path.join(options.work_dir, "selection-" .. i .. ".json")
        if state == "unstarted" then
            if entry.startedUtc or entry.finishedUtc or entry.work or #entry.observed > 0 or os.exists(record) then
                raise("Unstarted selection acquired execution evidence")
            end
        else
            local saved = f.data.read(record)
            if not entry.startedUtc or not entry.finishedUtc or not entry.work or
               saved.run ~= final.run or saved.selection ~= i or saved.work ~= entry.work or
               saved.startedUtc ~= entry.startedUtc or saved.finishedUtc ~= entry.finishedUtc or
               entry.startedUtc < final.startedUtc or entry.finishedUtc < entry.startedUtc or entry.finishedUtc > final.finishedUtc or
               saved.result ~= state or saved.suite ~= plan.name or saved.scope ~= plan.scope then
                raise("Missing or mismatched selection receipt for " .. plan.selector)
            end
            _same_sources(f, saved.sources, planned.sources, plan.selector)
            f.fixtures.equal_list(saved.requested, cases, "recorded request for " .. plan.selector)
            f.fixtures.equal_list(saved.observed, entry.observed, "recorded progress for " .. plan.selector)
            f.fixtures.equal_list(saved.completed, entry.completed, "recorded completions for " .. plan.selector)
            if state == "pass" then
                f.fixtures.equal_list(entry.observed, cases, "observed cases for " .. plan.selector)
            end
        end
    end
end

local function refuse_retained_records(f, plans)
    local files = {"plan.json", "result.json", "selection-1.json"}
    for index, name in ipairs(files) do
        local options = f.fixtures.options(f, "retained-" .. index, _inputs("normal"))
        local retained = path.join(options.work_dir, name)
        local original = "retained verification evidence for " .. name
        io.writefile(retained, original)
        f.fixtures.expect_error(function() f.runner.execute(options, plans) end,
            {"Refusing reused verification directory"})
        assert(io.readfile(retained) == original, "Existing verification record changed: " .. name)
        for _, other in ipairs(files) do
            if other ~= name then
                assert(not os.exists(path.join(options.work_dir, other)), "Refused batch published " .. other)
            end
        end
        f.fixtures.visits(f, "coordinators.txt", {})
    end
end

function check(f, spec)
    f.fixtures.pair(f)
    local plans = f.registry.select_cases(f.fixtures.discover(f), spec.selectors)
    if spec.id == "batch-partial-verdict" then refuse_retained_records(f, plans) end
    local options = f.fixtures.options(f, "batch", _inputs(spec.mode))
    if spec.mode == "pre-cancel" then
        io.writefile(path.join(options.work_dir, "CANCEL"), "cancel before first dispatch")
    elseif spec.mode == "cancel-after-alpha" then
        -- Signal between selections, after the first verdict has been committed.
        local first = path.join(options.work_dir, "selection-1.json")
        local cancel = path.join(options.work_dir, "CANCEL")
        options.cancelled = function()
            if os.isfile(first) and not os.exists(cancel) then
                io.writefile(cancel, "cancel before the next selection")
            end
            return f.ctx.cancelled()
        end
    end
    local reasons = {
        ["pre-cancel"] = {"cancelled before alpha/first"},
        ["cancel-after-alpha"] = {"cancelled before beta"},
        ["fail-beta"] = {"synthetic coordinator refusal"},
        ["change-current"] = {"Registered inputs changed while running for alpha"},
        ["change-prior"] = {"Registered inputs changed after dispatch for alpha"}
    }
    if spec.mode == "normal" then
        f.runner.execute(options, plans)
    elseif reasons[spec.mode] then
        local reason = f.fixtures.expect_error(function() f.runner.execute(options, plans) end, reasons[spec.mode])
        if spec.mode == "pre-cancel" then
            local source = path.join(plans[1].suite_dir, plans[1].cases[1].file)
            assert(reason:find("alpha/first [" .. source .. "]", 1, true), "Missing initial cancellation source")
        end
    else
        raise("Unknown batch fixture mode")
    end
    f.fixtures.visits(f, "coordinators.txt", spec.visits)
    _records(f, options, plans, spec)
    if spec.mode == "pre-cancel" then
        -- Withdraw after directory preparation, before the coordinator owns a start.
        local pending = f.fixtures.options(f, "before-coordinator", _inputs("normal"))
        pending.cancelled = function()
            return f.ctx.cancelled() or os.isdir(path.join(pending.work_dir, "1-alpha")) == true
        end
        local reason = f.fixtures.expect_error(function() f.runner.execute(pending, plans) end,
            {"cancelled before alpha"})
        local source = path.join(plans[1].suite_dir, plans[1].cases[1].file)
        assert(reason:find("alpha/first [" .. source .. "]", 1, true), "Missing prestart selection or source")
        _records(f, pending, plans, spec)
        f.fixtures.visits(f, "coordinators.txt", {})

        -- This time the coordinator runs, but its first case never starts.
        local active = f.fixtures.options(f, "before-case", _inputs("normal"))
        local dir = path.join(active.work_dir, "1-alpha", "first")
        active.diagnostic = true
        active.cancelled = function() return f.ctx.cancelled() or os.isdir(dir) == true end
        f.fixtures.expect_error(function() f.runner.execute(active, plans) end, {"cancelled before alpha/first"})
        _records(f, active, plans, {overall="cancelled", states={"cancelled","unstarted"}})
        local cancelled = f.data.read(path.join(active.work_dir, "selection-1.json"))
        assert(cancelled.diagnostic == true and #cancelled.observed == 0, "Incorrect withdrawn case evidence")
        f.fixtures.visits(f, "coordinators.txt", {"alpha/first"})
        f.fixtures.visits(f, "cases.txt", {})
        assert(os.isdir(dir) and not os.exists(path.join(dir, "verification.json")),
               "Withdrawn case acquired a verdict")
    elseif spec.id == "batch-partial-verdict" then
        local capture = f.fixtures.options(f, "diagnostic-partial", _inputs(spec.mode))
        capture.diagnostic = true
        f.fixtures.expect_error(function() f.runner.execute(capture, plans) end, {"synthetic coordinator refusal"})
        local function read(...)
            return f.data.read(path.join(capture.work_dir, ...))
        end
        local final, first, second = read("result.json"), read("selection-1.json"), read("selection-2.json")
        local row = read("1-alpha", "second", "verification.json")
        assert(final.diagnostic == true and final.result == "fail" and first.diagnostic == true
               and first.result == "diagnostic" and second.diagnostic == true and second.result == "fail"
               and row.diagnostic == true and row.result == "pass" and row.id == "second"
               and final.selections[3].result == "unstarted" and not final.selections[3].startedUtc
               and not os.exists(path.join(capture.work_dir, "selection-3.json")),
               "Lost diagnostic context or credited an unstarted selection")

        local collision = f.fixtures.options(f, "failure-receipt-collision", _inputs(spec.mode))
        local beta = path.join(collision.work_dir, "2-beta")
        local retained = path.join(collision.work_dir, "selection-2.json")
        local marker = "case-owned retained failure receipt"
        local inserted = false
        collision.cancelled = function()
            if not inserted and os.isdir(beta) then
                assert(not os.exists(retained) and not os.islink(retained), "Expected a fresh collision fixture")
                io.writefile(retained, marker)
                inserted = true
            end
            return f.ctx.cancelled()
        end
        local reason = f.fixtures.expect_error(function() f.runner.execute(collision, plans) end,
            {"synthetic coordinator refusal"})
        local primary = assert(reason:lower():find("synthetic coordinator refusal", 1, true))
        local secondary = assert(reason:find("Unable to write selection failure receipt", 1, true))
        assert(primary < secondary and inserted and io.readfile(retained) == marker,
            "Failure receipt collision obscured the original refusal or replaced retained evidence")
        local master = f.data.read(path.join(collision.work_dir, "result.json"))
        local kept = f.data.read(path.join(collision.work_dir, "selection-1.json"))
        local completed = f.data.read(path.join(collision.work_dir, "1-alpha", "second", "verification.json"))
        local failed, pending = master.selections[2], master.selections[3]
        assert(master.run == path.filename(collision.work_dir) and master.result == "fail" and
               #master.selections == 3 and kept.run == master.run and kept.selection == 1 and
               kept.result == "pass" and master.selections[1].result == "pass" and
               completed.run == master.run and completed.id == "second" and completed.result == "pass" and
               failed.run == master.run and failed.selection == 2 and failed.suite == "beta" and
               failed.result == "fail" and failed.startedUtc and failed.finishedUtc and
               type(master.error) == "string" and
               master.error:lower():find("synthetic coordinator refusal", 1, true) and
               reason:find(master.error, 1, true) and
               type(failed.receiptError) == "string" and
               failed.receiptError:find("Preserving existing record", 1, true) and
               failed.receiptError:find(retained, 1, true) and
               pending.result == "unstarted" and not pending.startedUtc and not pending.work and
               not os.exists(path.join(collision.work_dir, "selection-3.json")),
               "Missing failed master outcome or earlier selection after receipt collision")
        f.fixtures.equal_list(kept.completed, {"second"}, "retained selection completions")
        f.fixtures.equal_list(master.selections[1].completed, kept.completed, "master retained completions")
        f.fixtures.equal_list(failed.completed, {}, "failed selection completions")
        f.fixtures.equal_list(pending.completed, {}, "unstarted selection completions")
        f.fixtures.visits(f, "coordinators.txt", {"alpha/second","beta","alpha/second","beta","alpha/second","beta"})
        f.fixtures.visits(f, "cases.txt", {"second","second","second"})
    end
    if spec.mode == "cancel-after-alpha" then
        -- A hold can arrive during the post-case source recheck. Keep the
        -- existing case evidence without publishing a passing selection.
        local late = f.fixtures.options(f, "before-commit", _inputs("normal"))
        local record = path.join(late.work_dir,"1-alpha","second","verification.json")
        local seen = false
        late.cancelled = function()
            if os.isfile(record) then
                if seen then return true end
                seen = true
            end
            return f.ctx.cancelled()
        end
        f.fixtures.expect_error(function() f.runner.execute(late, plans) end, {"cancelled before committing alpha/second"})
        assert(f.data.read(record).result == "pass", "Missing completed case evidence")
        _records(f, late, plans, {overall="cancelled",states={"cancelled","unstarted","unstarted"}})
        f.fixtures.visits(f, "coordinators.txt", {"alpha/second","alpha/second"})
    end
end

-- WS-183: the run master must bind the Foundry native result by hash.
function native_result(f, spec)
    f.fixtures.declare(f, "rendering-foundry", {"first"})
    f.fixtures.declare(f, "beta", {"first"})
    local plans = f.registry.select_cases(f.registry.discover(f.root), {"rendering-foundry/first", "beta"})
    local function inputs_for(mode)
        return {
            ["rendering-foundry"] = {expected = "rendering-foundry", mode = mode},
            beta = {expected = "beta", mode = mode}
        }
    end
    local relative = "1-rendering-foundry/foundry/result.json"

    local bound = f.fixtures.options(f, "bound", inputs_for("normal"))
    f.runner.execute(bound, plans)
    local master = f.data.read(path.join(bound.work_dir, "result.json"))
    local native = master.selections[1].nativeResult
    assert(native and native.path == relative and
        native.sha256 == hash.sha256(path.join(bound.work_dir, relative)):upper(),
        "Run master does not bind the native result")
    assert(not master.selections[2].nativeResult, "Unrelated selection acquired a native result")

    -- Rewrite the native result once its hash is on record.
    local changed = f.fixtures.options(f, "changed", inputs_for("normal"))
    local target = path.join(changed.work_dir, relative)
    local record = path.join(changed.work_dir, "selection-1.json")
    local rewritten = false
    changed.cancelled = function()
        if not rewritten and os.isfile(record) then
            io.writefile(target, io.readfile(target) .. " ")
            rewritten = true
        end
        return f.ctx.cancelled()
    end
    f.fixtures.expect_error(function() f.runner.execute(changed, plans) end,
        {"Native result changed after its hash was recorded"})
    assert(rewritten and f.data.read(path.join(changed.work_dir, "result.json")).result == "fail",
        "Changed native result did not fail the run")

    local missing = f.fixtures.options(f, "missing", inputs_for("native-missing"))
    f.fixtures.expect_error(function() f.runner.execute(missing, plans) end, {"Missing or linked native result"})
    local refused = f.data.read(path.join(missing.work_dir, "result.json"))
    assert(refused.result == "fail" and refused.selections[1].result == "fail" and
        not refused.selections[1].nativeResult and refused.selections[2].result == "unstarted",
        "Missing native result was credited")
end

function inputs(f, spec)
    local missing = path.join(f.work, "required-batch-input.rs")
    local relative = path.relative(missing, f.ctx.root):gsub("\\", "/")
    f.fixtures.pair(f, nil, function(manifest)
        assert(manifest.cases[1].id == "first", "Unexpected snapshot case")
        manifest.cases[1].native_source = relative
    end)
    local plans = f.registry.select_cases(f.fixtures.discover(f), spec.selectors)
    if #spec.invalid ~= 3 then raise("Missing invalid input mappings") end
    for index, map in ipairs(spec.invalid) do
        local options = f.fixtures.options(f, "bad-input-" .. index, map)
        f.fixtures.expect_error(function() f.runner.execute(options, plans) end, {"Unexpected or invalid suite input"})
        f.fixtures.visits(f, "coordinators.txt", {})
    end
    -- The second selection needs a declared source that is absent at capture.
    -- The first selection must stay unstarted and the run must publish nothing.
    local options = f.fixtures.options(f, "missing-source", _inputs("normal"))
    local message = f.fixtures.expect_error(function() f.runner.execute(options, plans) end,
        {"Missing or linked source"})
    assert(message:find("required-batch-input.rs", 1, true), "Missing source refusal names a different input")
    for _, name in ipairs({"plan.json", "result.json", "selection-1.json", "selection-2.json"}) do
        assert(not os.exists(path.join(options.work_dir, name)), "Missing source published " .. name)
    end
    f.fixtures.visits(f, "coordinators.txt", {})
    io.writefile(missing, "// case-owned snapshot source")

    local root = f.ctx.root
    local preflight = f.registry.read(path.join(root, "tools/tests/suites/launch-preflight"))
    local plan = f.registry.select_cases({preflight}, {"launch-preflight/missing-executable-path"})[1]
    local sources = import("core.verification_sources",
        {rootdir=path.join(root, "tools/pipeline"), anonymous=true})
    local input = "tools/workflow/process-preflight.lua"
    local expected_digest = hash.sha256(path.join(root, input)):upper()
    local count = 0
    for _, row in ipairs(sources.capture({root=root, host=f.ctx.host, target=f.ctx.target}, plan)) do
        if row.path == input then
            assert(row.sha256 == expected_digest, "Preflight process source digest differs")
            count = count + 1
        end
    end
    assert(count == 1, "Preflight process source must be pinned exactly once")

    -- Resolve required external inputs for the complete plan before any case runs.
    local prepare = import("core.verification_inputs",
        {rootdir=path.join(f.ctx.root, "tools/pipeline"), anonymous=true}).prepare
    local startup = {name="launch-startup", scope="case", cases={{id="blank"}}}
    local external = {name="rendering-timing", scope="case"}
    local given = {Program={"client"}, Dependencies={"tree"}, Work="fresh"}
    local request = {inputs={["launch-startup"]=given}, root=f.ctx.root, can_execute=true,
                     host="windows", target="windows", host_arch="x86_64", target_arch="x86_64"}
    f.fixtures.expect_error(function() prepare(request, {startup, external}) end, {"ManifestPath"})
    request.inputs["rendering-timing"] = {ManifestPath="manifest.json"}
    prepare(request, {startup, external})
    request.host, request.target = "linux", "linux"
    f.fixtures.expect_error(function() prepare(request, {startup, external}) end, {"Expected an absolute Linker"})
    local tool = path.join(f.work,"mock-driver")
    io.writefile(tool, "synthetic tool pin")
    local renderer = request.inputs["rendering-timing"]
    renderer.Linker, renderer.LinkerSha256 = tool, hash.sha256(tool)
    prepare(request, {startup, external})
    renderer.SDKROOT = f.work
    f.fixtures.expect_error(function() prepare(request, {startup, external}) end, {"Unexpected host tool input"})
    renderer.SDKROOT = nil
    for _, key in ipairs({"Program", "Dependencies", "Work"}) do
        local old = given[key]
        given[key] = "  "
        f.fixtures.expect_error(function() prepare(request, {startup}) end, {"Missing or invalid " .. key})
        given[key] = old
    end
    startup.scope = "suite"
    prepare({inputs={}}, {startup})
    f.fixtures.visits(f, "coordinators.txt", {})
    f.runner.execute(f.fixtures.options(f, "valid", _inputs("normal")), plans)
    f.fixtures.visits(f, "coordinators.txt", spec.selectors)
end

-- Only the synthetic coordinators see these public suite names. The calls use
-- the master preparation path, including its offline enforcement and replay scope.
function paired_trial_inputs(f, spec)
    local root = path.join(f.work, "trial-inputs")
    local plan = {
        name = "gameplay-trial-pair",
        suite_dir = path.join(root, "tools/tests/suites/gameplay-trial-pair"),
        cases = {{id = "compare-both-original-legs", file = "cases/compare-both-original-legs.json"}}
    }
    for _, name in ipairs({"xmake.lua", "tools/tests/expected.json", "tools/tests/register.json",
                            "tools/tests/server-groups.json", "tools/pipeline/domains/build/catalog.json",
                            "tools/pipeline/domains/build/process.lua",
                            "tools/tests/suites/gameplay-trial-pair/suite.json",
                            "tools/tests/suites/gameplay-trial-pair/run.lua",
                            "tools/tests/suites/gameplay-trial-pair/cases/compare-both-original-legs.json"}) do
        local file = path.join(root, name)
        os.mkdir(path.directory(file))
        io.writefile(file, "{}")
    end

    local expected = {}
    for _, name in ipairs({"Manifest", "References", "zero", "impaired"}) do
        local relative = "tools/live/gameplay/paired-fixtures/positive/" .. name .. ".json"
        local file = path.join(root, relative)
        os.mkdir(path.directory(file))
        os.cp(path.join(f.ctx.root, relative), file)
        expected[relative] = hash.sha256(path.join(f.ctx.root, relative)):upper()
    end

    local sources = import("core.verification_sources",
        {rootdir = path.join(f.ctx.root, "tools/pipeline"), anonymous = true})
    local options = {root = root, host = f.ctx.host, target = f.ctx.target}
    local frozen = sources.capture(options, plan)
    local seen = {}
    for _, row in ipairs(frozen) do
        if expected[row.path] then
            assert(not seen[row.path] and row.sha256 == expected[row.path],
                "Wrong paired fixture source pin: " .. row.path)
            seen[row.path] = true
        end
    end
    for relative in pairs(expected) do
        assert(seen[relative], "Missing paired fixture source pin: " .. relative)
        local file = path.join(root, relative)
        local original = io.readfile(file)
        io.writefile(file, original .. " ")
        f.fixtures.expect_all(function() sources.check(options, plan, frozen, "after dispatch") end,
            {"Registered inputs changed after dispatch for gameplay-trial-pair", "[" .. relative .. "]"})
        os.cp(path.join(f.ctx.root, relative), file)
    end
    sources.check(options, plan, frozen, "after dispatch")
    -- Control: a refusal that names no path must not satisfy the assertion.
    f.fixtures.expect_error(function()
        f.fixtures.expect_all(function() raise("Registered inputs changed after dispatch") end,
            {"Registered inputs changed after dispatch", "[tools/live]"})
    end, {"Unexpected refusal"})
end

function offline(f, spec)
    f.fixtures.declare(f, "native-world", {"g1-runtime-graph"})
    f.fixtures.declare(f, "launch-trial-rust", {"client-exact-modes-and-window"})
    f.fixtures.declare(f, "native-abi", {"guest-inventory"})
    local suites = f.registry.discover(f.root)
    local visits = {}
    if #spec.execute ~= 5 or #spec.invalid ~= 3 then raise("Incomplete offline coverage") end
    for index, selector in ipairs(spec.execute) do
        local plans = f.registry.select_cases(suites, {selector})
        local name = plans[1].name
        for j, invalid in ipairs(spec.invalid) do
            local options = f.fixtures.options(f, "invalid-" .. index .. "-" .. j, {[name] = {expected = name}})
            options.offline = invalid
            f.fixtures.expect_error(function() f.runner.execute(options, plans) end, {"Registered execution requires offline mode"})
            f.fixtures.visits(f, "coordinators.txt", visits)
            local overrides = {[name] = {expected = name, Offline = invalid}}
            local conflict = f.fixtures.options(f, "override-" .. index .. "-" .. j, overrides)
            f.fixtures.expect_error(function() f.runner.execute(conflict, plans) end, {"Offline must be true"})
            f.fixtures.visits(f, "coordinators.txt", visits)
        end
        local original = {[name] = {expected = name}}
        local options = f.fixtures.options(f, "execute-" .. index, original)
        f.runner.execute(options, plans)
        if original[name].Offline ~= nil then raise("Offline dispatch mutated its caller") end
        table.insert(visits, selector)
        local explicit = {[name] = {expected = name, Offline = true}}
        f.runner.execute(f.fixtures.options(f, "explicit-" .. index, explicit), plans)
        table.insert(visits, selector)
    end
    local replay = f.registry.select_cases(suites, {spec.replay})
    local options = f.fixtures.options(f, "replay", {
        ["native-abi"] = {expected = "native-abi", replay = true, RunId = "evidence"}
    })
    f.runner.execute(options, replay)
    table.insert(visits, spec.replay)
    f.fixtures.visits(f, "coordinators.txt", visits)
end
