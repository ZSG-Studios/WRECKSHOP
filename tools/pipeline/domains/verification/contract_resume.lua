-- Exercise the registered runner against a disposable repository.
local bytes = import("core.base.bytes", {anonymous=true})

local function fresh_directory(directory)
    assert(not os.exists(directory) and not os.islink(directory),
           "Refusing an existing resume fixture directory " .. directory)
    os.mkdir(directory)
    assert(os.isdir(directory) and not os.islink(directory),
           "Invalid resume fixture directory " .. directory)
end

local function fixture_root(f, spec)
    local run = f.ctx.run_id
    assert(type(run) == "string" and
           run:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"),
           "Expected the owning verification UUID")
    assert(path.filename(f.work) == spec.id and os.isdir(f.work) and not os.islink(f.work),
           "Resume fixture case identity differs")
    local pointer = path.join(f.work, "resume-fixture-root.json")
    assert(not os.exists(pointer) and not os.islink(pointer), "Resume fixture pointer already exists")
    local data_root = path.join(f.ctx.root, ".data")
    local area = path.join(data_root, "vf")
    assert(os.isdir(data_root) and not os.islink(data_root), "Invalid checkout data root")
    if not os.isdir(area) then fresh_directory(area) end
    assert(not os.islink(area), "Linked resume fixture area")

    -- Scope the short path to one case of one outer run; a collision is refused.
    local identity = hash.sha256(bytes(run:lower() .. "/" .. spec.id)):sub(1,20):lower()
    local root = path.join(area, identity)
    fresh_directory(root)
    local relative = path.relative(root,f.ctx.root):gsub("\\","/")
    f.data.write(pointer, {
        schema=1, run=run, case=spec.id, root=relative,
        repositories={batch="b/repository", denial=spec.mode == "unqualified-original" and "d/repository" or nil,
                      native=spec.mode == "unqualified-original" and "n/repository" or nil,
                      partial=spec.mode == "retry-failed-and-continue" and "p/repository" or nil}
    })
    local recorded = f.data.read(pointer)
    assert(recorded.run == run and recorded.case == spec.id and recorded.root == relative,
           "Resume fixture pointer did not bind the new root")
    return root
end

local function fixture_context(f, root, branch)
    local directory = path.join(root, branch)
    fresh_directory(directory)
    return f.fixtures.context(f.ctx, directory,
        {runner=f.runner, registry=f.registry, data=f.data, fixtures=f.fixtures})
end

local baseline = {"alpha/first", "beta/second", "gamma/third"}
local trace_name = "resume-visits.txt"

local function revise(f, suite, id, fail, revision)
    local file = path.join(f.suites, suite, "cases", id .. ".json")
    assert(os.isfile(file) and not os.islink(file), "Missing fixture source to repair")
    io.writefile(file, string.format(
        '{"suite":"%s","id":"%s","fail":%s,"revision":"%s"}' .. "\n",
        suite, id, tostring(fail), revision))
end

local function setup_root(f)
    for _, relative in ipairs({"xmake.lua", "tools/tests/register.json",
        "tools/tests/server-groups.json", "tools/pipeline/domains/build/process.lua",
        "tools/pipeline/domains/build/catalog.json"}) do
        local target = path.join(f.root, relative)
        os.mkdir(path.directory(target))
        os.cp(path.join(f.ctx.root, relative), target)
    end
end

local function setup(f, mode, denied)
    setup_root(f)
    local drift = mode == "passed-input-drift"
    local selectors = drift and
        {"alpha/first", "delta/fourth", "beta/second", "gamma/third"} or baseline
    local required, counts, inputs = f.data.array(), {}, {}
    local declarations = f.registry.copy(selectors)
    if mode == "independent-batch" then table.insert(declarations, "delta/fourth") end
    for _, selector in ipairs(declarations) do
        local suite, id = selector:match("^([^/]+)/([^/]+)$")
        f.fixtures.declare(f, suite, {id})
        io.writefile(path.join(f.suites, suite, "run.lua"),
                     io.readfile(path.join(f.ctx.suite_dir, "resume-fixture.lua")))
        table.insert(required, suite)
        counts[suite] = 1
        inputs[suite] = {pipeline=path.join(f.ctx.root, "tools", "pipeline"),
            trace=path.join(f.suites, trace_name), refuse=denied and "beta" or nil}
    end
    f.data.write(path.join(f.root, "tools", "tests", "expected.json"),
                 {RequiredSuites=required, RegisteredCounts=counts})
    revise(f, "beta", "second", not denied, "initial")
    if mode == "two-failures" then revise(f, "gamma", "third", true, "initial") end
    return selectors, inputs
end

local function options(f, selectors, inputs, original, cancel, route)
    local inventory, pending = f.registry.discover(f.root)
    assert(#pending == 0, "Missing disposable registry entries")
    local plans = f.registry.select_cases(inventory, selectors)
    local requested_inputs = {}
    for _, plan in ipairs(plans) do requested_inputs[plan.name] = inputs[plan.name] end
    local run = {root=f.root, host=f.ctx.host, target=f.ctx.target,
        host_arch=f.ctx.host_arch, target_arch=f.ctx.target_arch,
        host_exe_suffix=f.ctx.host_exe_suffix, target_exe_suffix=f.ctx.target_exe_suffix,
        exe_suffix=f.ctx.exe_suffix, can_execute=f.ctx.can_execute, offline=true,
        inputs=requested_inputs, route=route or "test-batch", work_dir=f.runner.workspace(f.root),
        resume_from=original}
    run.cancelled = function()
        return f.ctx.cancelled() or (cancel == true and
            os.isfile(path.join(run.work_dir, "selection-1.json")))
    end
    return run, plans
end

local function read(f, run, name)
    return f.data.read(path.join(run.work_dir, name or "result.json"))
end

local function retain(run, paths)
    local records = {}
    for _, relative in ipairs(paths) do
        local file = path.join(run.work_dir, relative)
        assert(os.isfile(file) and not os.islink(file), "Missing original evidence " .. relative)
        records[file] = io.readfile(file, {encoding="binary"})
    end
    return records
end

local function unchanged(records)
    for file, expected in pairs(records) do
        assert(io.readfile(file, {encoding="binary"}) == expected, "Original proof changed " .. file)
    end
end

local function check_plan(f, run, selectors)
    local plan = read(f, run, "plan.json")
    assert(plan.result == "incomplete" and #plan.selections == #selectors,
           "Resume did not preserve the complete logical plan")
    for index, selector in ipairs(selectors) do
        local suite, id = selector:match("^([^/]+)/([^/]+)$")
        assert(plan.selections[index].suite == suite, "Wrong logical selection")
        f.fixtures.equal_list(plan.selections[index].requested, {id}, "logical requested case")
    end
end

local function check_reused(f, run, selectors, index)
    check_plan(f, run, selectors)
    local terminal = read(f, run)
    local carried = terminal.selections[index]
    local _, id = selectors[index]:match("^([^/]+)/([^/]+)$")
    assert(terminal.resumeOrigin and terminal.resumeOrigin.run == run.resume_from,
           "Resume did not bind its immediate predecessor")
    assert(terminal.result == "pass" and terminal.run == path.filename(run.work_dir) and
           #terminal.selections == #selectors, "Resume terminal differs")
    f.fixtures.equal_list(carried.reused, {id}, "reused case")
    assert(not carried.startedUtc and not carried.work and #carried.observed == 0,
           "Original case claimed a fresh coordinator start or progress")
end

local function refuse(f, selectors, inputs, origin, visits)
    local run, plans = options(f, selectors, inputs, origin)
    f.fixtures.expect_error(function() f.runner.execute(run, plans) end,
                            {"resume", "verification original", "receipt", "eligible"})
    f.fixtures.visits(f, trace_name, visits)
    for index, plan in ipairs(plans) do
        assert(not os.exists(path.join(run.work_dir, tostring(index) .. "-" .. plan.name)),
               "Refused resume allocated a dispatch directory")
    end
end

local function bad_original(f, selectors, inputs, origin, original, frozen)
    local bad = path.join(original.work_dir, "1-alpha", "first", "verification.json")
    try {
        function()
            io.writefile(bad, '{"result":"pass"}' .. "\n")
            refuse(f, selectors, inputs, origin, {"alpha/first", "beta/second"})
        end,
        finally {function() io.writefile(bad, frozen[bad], {encoding="binary"}) end}
    }
    refuse(f, {"beta/second", "alpha/first", "gamma/third"}, inputs, origin,
           {"alpha/first", "beta/second"})
    unchanged(frozen)
end

local function next_failure(f, selectors, inputs, retried, plans)
    f.fixtures.expect_error(function() f.runner.execute(retried, plans) end,
                            {"fixture case failed: third"})
    local result = read(f, retried)
    assert(result.result == "fail" and result.resumeFailure and
           result.resumeFailure.caseId == "third", "Second failure lost its typed case terminal")
    check_plan(f, retried, selectors)
    f.fixtures.visits(f, trace_name, {"alpha/first", "beta/second", "beta/second", "gamma/third"})
    local frozen = retain(retried, {"plan.json", "result.json", "selection-3.json",
                                  "3-gamma/third/verification.json"})
    revise(f, "gamma", "third", false, "repaired")
    local final, final_plans = options(f, selectors, inputs, path.filename(retried.work_dir))
    f.runner.execute(final, final_plans)
    check_reused(f, final, selectors, 1)
    check_reused(f, final, selectors, 2)
    f.fixtures.visits(f, trace_name,
                     {"alpha/first", "beta/second", "beta/second", "gamma/third", "gamma/third"})
    unchanged(frozen)
end

local function check_partial_suite(f)
    setup_root(f)
    f.fixtures.declare(f, "verification-contract", {"first", "second", "third"})
    io.writefile(path.join(f.suites, "verification-contract", "run.lua"),
                 io.readfile(path.join(f.ctx.suite_dir, "resume-fixture.lua")))
    f.data.write(path.join(f.root, "tools", "tests", "expected.json"),
                 {RequiredSuites=f.data.array({"verification-contract"}), RegisteredCounts={["verification-contract"]=3}})
    local inputs = {["verification-contract"]={pipeline=path.join(f.ctx.root, "tools", "pipeline"),
                           trace=path.join(f.suites, trace_name)}}
    revise(f, "verification-contract", "second", true, "initial")
    local initial, plans = options(f, {"verification-contract"}, inputs, nil, false, "test-suite")
    f.fixtures.expect_error(function() f.runner.execute(initial, plans) end,
                            {"fixture case failed: second"})
    f.fixtures.visits(f, trace_name, {"verification-contract/first", "verification-contract/second"})
    local frozen = retain(initial, {"plan.json", "result.json", "selection-1.json",
                                  "1-verification-contract/first/verification.json", "1-verification-contract/second/verification.json"})
    revise(f, "verification-contract", "second", false, "repaired")
    local retried, selected = options(f, {"verification-contract"}, inputs, path.filename(initial.work_dir), false, "test-suite")
    f.runner.execute(retried, selected)
    local full_plan = read(f, retried, "plan.json")
    local result = read(f, retried)
    assert(result.result == "pass" and #result.selections == 1 and result.selections[1].scope == "suite",
           "Partial resume changed the requested suite verdict")
    f.fixtures.equal_list(full_plan.selections[1].requested, {"first", "second", "third"}, "full suite plan")
    f.fixtures.equal_list(result.selections[1].reused, {"first"}, "suite reused cases")
    f.fixtures.equal_list(result.selections[1].observed, {"second", "third"}, "suite fresh progress")
    f.fixtures.equal_list(result.selections[1].completed, {"first", "second", "third"}, "suite completions")
    f.fixtures.visits(f, trace_name, {"verification-contract/first", "verification-contract/second", "verification-contract/second", "verification-contract/third"})
    assert(not os.exists(path.join(retried.work_dir, "1-verification-contract", "first")),
           "Partial suite created fresh work for an original pass")
    unchanged(frozen)
end

function check(f, spec)
    local mode = spec.mode
    local function scenario(context, denied)
        local selectors, inputs = setup(context, mode, denied)
        local cancel = mode == "cancelled-original"
        local initial, plans = options(context, selectors, inputs, nil, cancel)
        local cause = cancel and "cancelled" or denied and
            "fixture coordinator denied before a case" or "fixture case failed: second"
        context.fixtures.expect_error(function() context.runner.execute(initial, plans) end, {cause})
        local original = path.filename(initial.work_dir)
        local terminal = read(context, initial)
        assert(terminal.result == (cancel and "cancelled" or "fail") and
               terminal.selections[1].result == "pass" and
               terminal.selections[#selectors].result == "unstarted", "Wrong original failure boundary")

        if cancel or denied then
            assert(terminal.resumeFailure == nil, "Interruption or denial was classified as a case failure")
            local frozen = retain(initial, {"plan.json", "result.json", "selection-1.json"})
            refuse(context, selectors, inputs, original, {selectors[1]})
            unchanged(frozen)
            return
        end

        local drift = mode == "passed-input-drift"
        local beta_index = drift and 3 or 2
        local failure = assert(terminal.resumeFailure, "Missing typed case failure")
        assert(failure.kind == "case-failed" and failure.selection == beta_index and
               failure.caseId == "second", "The failed case is not the resume cause")
        local first_proofs = terminal.selections[1].caseProofs
        assert(context.data.is_array(first_proofs) and #first_proofs == 1 and
               first_proofs[1].id == "first" and first_proofs[1].run == original and
               first_proofs[1].selection == 1, "Original pass has no ordered case proof")
        local visits = drift and {"alpha/first", "delta/fourth", "beta/second"} or
                                      {"alpha/first", "beta/second"}
        context.fixtures.visits(context, trace_name, visits)
        local frozen = retain(initial, {"plan.json", "result.json", "selection-1.json",
            "1-alpha/first/verification.json", "selection-" .. beta_index .. ".json",
            beta_index .. "-beta/second/verification.json"})
        revise(context, "beta", "second", false, "repaired")

        if mode == "unqualified-original" then
            bad_original(context, selectors, inputs, original, initial, frozen)
            return
        end

        local independent
        if mode == "independent-batch" then
            local disjoint, disjoint_plans = options(context, {"delta/fourth"}, inputs)
            context.runner.execute(disjoint, disjoint_plans)
            assert(read(context, disjoint).result == "pass", "Independent batch did not finish")
            independent = retain(disjoint, {"plan.json", "result.json", "selection-1.json",
                                            "1-delta/fourth/verification.json"})
            context.fixtures.visits(context, trace_name, {"alpha/first", "beta/second", "delta/fourth"})
            unchanged(frozen)
        end
        if drift then revise(context, "alpha", "first", false, "changed") end

        local retried, retry_plans = options(context, selectors, inputs, original)
        if mode == "two-failures" then
            next_failure(context, selectors, inputs, retried, retry_plans)
        else
            context.runner.execute(retried, retry_plans)
            if drift then
                check_reused(context, retried, selectors, 2)
                local actual = {}
                for value in io.readfile(path.join(context.suites, trace_name)):gmatch("[^\r\n]+") do
                    table.insert(actual, value)
                end
                assert(#actual == 6 and actual[6] == "gamma/third" and
                       (actual[4] == "beta/second" and actual[5] == "alpha/first"),
                       "Invalid prior work or failed case did not run before pending work")
            else
                check_reused(context, retried, selectors, 1)
                local expected = {"alpha/first", "beta/second"}
                if independent then table.insert(expected, "delta/fourth") end
                table.join2(expected, {"beta/second", "gamma/third"})
                context.fixtures.visits(context, trace_name, expected)
            end
        end
        if independent then unchanged(independent) end
        unchanged(frozen)
    end

    local root = fixture_root(f, spec)
    if mode == "unqualified-original" then
        scenario(fixture_context(f, root, "d"), true)
        local checker = import("domains.verification.contract_resume_native",
                               {rootdir=path.join(f.ctx.root, "tools", "pipeline"), anonymous=true})
        checker.check(fixture_context(f, root, "n"))
    end
    scenario(fixture_context(f, root, "b"), false)
    if mode == "retry-failed-and-continue" then
        check_partial_suite(fixture_context(f, root, "p"))
    end
end
