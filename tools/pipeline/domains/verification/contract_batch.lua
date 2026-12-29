local function _inputs(mode)
    return {alpha = {expected = "alpha", mode = mode}, beta = {expected = "beta", mode = mode}}
end

local function _names(plan)
    local names = {}
    for _, row in ipairs(plan.cases) do table.insert(names, row.id) end
    return names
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
        local entry = final.selections[i]
        local state = spec.states[i]
        if initial.selections[i].result ~= "unstarted" or entry.suite ~= plan.name or
           entry.scope ~= plan.scope or entry.result ~= state then
            raise("Selection status or scope differs at " .. plan.selector)
        end
        local cases = _names(plan)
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
               saved.run ~= final.run or saved.selection ~= i or entry.run ~= final.run or entry.selection ~= i or
               saved.startedUtc ~= entry.startedUtc or saved.finishedUtc ~= entry.finishedUtc or
               entry.startedUtc < final.startedUtc or entry.finishedUtc < entry.startedUtc or entry.finishedUtc > final.finishedUtc or
               saved.result ~= state or saved.suite ~= plan.name or saved.scope ~= plan.scope then
                raise("Missing or mismatched selection receipt for " .. plan.selector)
            end
            f.fixtures.equal_list(saved.completed, entry.completed, "recorded completions for " .. plan.selector)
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
        f.fixtures.visits(f, "coordinators.txt", {"alpha/second","beta","alpha/second","beta"})
        f.fixtures.visits(f, "cases.txt", {"second","second"})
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
