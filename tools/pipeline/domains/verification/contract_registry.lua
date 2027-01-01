local function _field(value, field)
    local which, key = field:match("^(%a+)%.(%a+)$")
    if which == "first" then return value.cases[1], key end
    if which == "second" then return value.cases[2], key end
    return value, field
end

function nested(f, spec)
    f.fixtures.pair(f)
    local nested = path.join(f.suites, spec.directory)
    os.mkdir(nested)
    f.data.write(path.join(nested, "suite.json"), {name = "incomplete"})
    local suites = f.fixtures.discover(f)
    f.fixtures.equal_list({suites[1].name, suites[2].name}, spec.expected, "visible suites")
    f.fixtures.visits(f, "coordinators.txt", {})
end

function manifest(f, spec)
    local base = f.fixtures.context(f.ctx, path.join(f.work, "baseline"), f)
    f.fixtures.pair(base)
    f.fixtures.discover(base)
    local reasons
    if spec.omit then
        f.fixtures.pair(f, spec.omit)
        reasons = {"Missing or misnamed source for alpha" .. (spec.omit == "run.lua" and "" or "/second") ..
                   " [" .. spec.omit .. "]"}
    else
        f.fixtures.pair(f, nil, function(alpha)
            local target, key = _field(alpha, spec.field)
            if target[key] == nil or target[key] == spec.value then raise("Invalid fixture mutation") end
            target[key] = spec.value
        end)
        local key = spec.field:match("([%a]+)$")
        if key == "id" then reasons = {"Invalid or duplicate case"}
        elseif spec.field == "second.file" then reasons = {"Invalid or repeated source for alpha/second"}
        elseif key == "file" then reasons = {"Invalid source segment for alpha/first"}
        else reasons = {"Invalid suite declaration"} end
    end
    f.fixtures.expect_error(function() f.registry.discover(f.root) end, reasons)
    f.fixtures.visits(f, "coordinators.txt", {})
end

function selection(f, spec)
    f.fixtures.pair(f)
    local available = f.fixtures.discover(f)
    local baseline = f.registry.select_cases(available, {"beta/second", "alpha"})
    if #baseline ~= 2 or baseline[1].name ~= "beta" or baseline[1].scope ~= "case" or
       #baseline[1].cases ~= 1 or baseline[1].cases[1].file ~= "cases/second.json" or
       baseline[2].name ~= "alpha" or baseline[2].scope ~= "suite" or #baseline[2].cases ~= 2 or
       baseline[2].suite_dir ~= path.join(f.suites, "alpha") or
       baseline[2].coordinator ~= "run.lua" then
        raise("The baseline batch lost its selector order, scope or source")
    end
    if spec.reason then
        local reasons = {suite = "Unknown or unported suite absent", case = "Unknown or ambiguous case alpha/absent",
                         selector = "Invalid test selector", overlap = "Overlapping selection at "}
        f.fixtures.expect_error(function() f.registry.select_cases(available, spec.selectors) end, {reasons[spec.reason]})
    else
        local selected = {}
        for _, plan in ipairs(f.registry.select_cases(available, spec.selectors)) do
            for _, row in ipairs(plan.cases) do table.insert(selected, plan.name .. "/" .. row.id) end
        end
        f.fixtures.equal_list(selected, spec.expected, "selection")
    end
    if spec.id == "unknown-suite" then
        local reason = "Suite beta is absent from expected.json registration baseline"
        f.data.write(path.join(f.root, "tools", "tests", "expected.json"), {
            RegisteredCounts = {alpha=2, gamma=1},
            RequiredSuites = f.data.array({"alpha", "gamma"})
        })
        f.fixtures.expect_error(function() f.registry.discover(f.root) end, {reason})
        local listed, pending = f.registry.discover(f.root, true)
        assert(#listed == 1 and listed[1].name == "alpha" and #pending == 2 and
            pending[1].name == "beta" and pending[1].reason == "invalid" and
            pending[1].detail:find(reason, 1, true) and
            pending[2].name == "gamma" and pending[2].reason == "missing",
            "Listing accepted an undeclared suite or lost the missing required suite")
        f.fixtures.expect_error(function() f.registry.select_cases(listed, {"beta"}) end,
            {"Unknown or unported suite beta"})
        local plans = f.registry.select_cases(listed, {"alpha/first"})
        assert(#plans == 1 and plans[1].selector == "alpha/first", "Registered alpha is not selectable")

        -- Mutate only the disposable baseline after execute has frozen its bytes.
        local baseline = path.join(f.root, "tools", "tests", "expected.json")
        local original = io.readfile(baseline)
        io.writefile(path.join(f.root, "xmake.lua"), "-- synthetic repository marker")
        for _, file in ipairs({"tools/tests/register.json", "tools/tests/server-groups.json",
                              "tools/pipeline/domains/build/catalog.json",
                              "tools/pipeline/domains/build/process.lua"}) do
            local full = path.join(f.root, file)
            os.mkdir(path.directory(full))
            io.writefile(full, "{}")
        end
        local options = f.fixtures.options(f, "changed-baseline", {alpha = {expected = "alpha"}})
        options.root = f.root
        local mutated = false
        options.cancelled = function()
            if not mutated and os.isfile(path.join(options.work_dir, "plan.json")) then
                io.writefile(baseline, original .. " ")
                mutated = true
            end
            return f.ctx.cancelled()
        end
        f.fixtures.expect_error(function() f.runner.execute(options, plans) end,
            {"Registered inputs changed before dispatch for alpha [tools/tests/expected.json]"})
        local refused = f.data.read(path.join(options.work_dir, "result.json"))
        local selection = refused.selections[1]
        assert(mutated and refused.result == "fail" and selection.result == "unstarted" and
               not selection.startedUtc and not selection.work and #selection.observed == 0 and #selection.completed == 0 and
               not os.exists(path.join(options.work_dir, "selection-1.json")),
               "Changed baseline acquired execution evidence")
    end
    f.fixtures.visits(f, "coordinators.txt", {})
end

function verdict(f, spec)
    f.fixtures.pair(f)
    local plan = f.fixtures.plan(f, spec.selector)
    local value = {suite = "alpha", scope = plan.scope, result = "pass", cases = {}}
    for _, row in ipairs(plan.cases) do
        table.insert(value.cases, {id = row.id, file = row.file, result = "pass"})
    end
    f.registry.validate(plan, value)
    local target, key = _field(value, spec.field)
    if spec.field == "verdict" and spec.mutation == "wrap" then value = {value}
    elseif target[key] == nil then raise("Missing mutation target " .. spec.field)
    elseif spec.mutation == "wrap" then target[key] = {target[key]}
    elseif spec.mutation == "unwrap" then target[key] = target[key][1]
    elseif spec.mutation == "remove" then target[key] = nil
    elseif spec.mutation == "set" then target[key] = spec.value
    elseif spec.mutation == "drop-last" then table.remove(value.cases)
    elseif spec.mutation == "repeat-first" then value.cases[2] = value.cases[1]
    elseif spec.mutation == "append" then
        table.insert(value.cases, {id = spec.value, file = value.cases[1].file, result = "pass"})
    else raise("Unknown verdict mutation " .. spec.mutation) end
    local reasons = {"alpha requires one passing", "Unexpected, failed or repeated case alpha/"}
    f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
    if spec.id == "failed-case" or spec.id == "failed-suite" then
        target[key] = "pass"
        for _, field in ipairs({"skipped", "blocked", "cancelled", "diagnostic", "incomplete", "ignored", "failure", "error"}) do
            target[field] = true
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
            target[field] = nil
        end
        target.exitCode = 1
        f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
        target.exitCode = nil
        target.success = false
        f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
        target.success = nil
        target.run = "current"
        f.registry.validate(plan, value, "current")
        f.fixtures.expect_error(function() f.registry.validate(plan, value, "other") end, reasons)
        target.run = nil
        if spec.id == "failed-suite" then
            value.cases[1], value.cases[2] = value.cases[2], value.cases[1]
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
            value.cases[1], value.cases[2] = value.cases[2], value.cases[1]
            value.passed = #plan.cases - 1
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, {"Conflicting passed result count"})
            value.passed = #plan.cases
            value.counts = {skipped=1}
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, {"Conflicting skipped result count"})
            value.counts = {incomplete=1}
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, {"Conflicting incomplete result count"})
            value.counts = {executed=#plan.cases-1}
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, {"Conflicting executed result count"})
        else
            target.counts = {skipped=1}
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
            target.counts = {passed=0}
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
            target.counts = nil
            for _, field in ipairs({"passed", "total", "count", "expected", "selected", "executed"}) do
                target[field], target.counts = 1, {[field]=1}
                f.registry.validate(plan, value)
                target[field] = 0
                assert(not f.registry.matches_case(plan, 2, target, nil, true), "Conflicting progress count " .. field)
                f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
                target[field], target.counts[field] = 1, 0
                assert(not f.registry.matches_case(plan, 2, target, nil, true), "Conflicting nested progress count " .. field)
                f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
                target[field], target.counts = nil, nil
            end
            f.registry.validate(plan, value)
            assert(f.registry.matches_case(plan, 2, plan.cases[2], "current", true))
            assert(not f.registry.matches_case(plan, 1, plan.cases[2], "current", true))
            target.suite = "beta"
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
            target.suite, target.scope = nil, "case"
            f.fixtures.expect_error(function() f.registry.validate(plan, value) end, reasons)
        end
    end
end

function coverage(f, spec)
    local registered = f.registry.read(f.ctx.suite_dir)
    local files = os.files(path.join(f.ctx.suite_dir, "cases", "*.json"))
    if registered.name ~= spec.suite or #registered.cases ~= spec.count or #files ~= spec.count then
        raise("Verification files and registration differ")
    end
    local names = {}
    for _, row in ipairs(registered.cases) do
        if names[row.id] or row.file ~= "cases/" .. row.id .. ".json" then raise("Invalid case " .. row.id) end
        names[row.id] = true
    end
    for _, file in ipairs(files) do
        local id = path.basename(file)
        if not names[id] or f.data.read(file).id ~= id then raise("Unregistered or mislabeled case " .. file) end
        names[id] = nil
    end
    for id in pairs(names) do raise("Missing case source " .. id) end
end

function unused(f, spec)
    local suites = {f.registry.read(f.ctx.suite_dir)}
    local plans = f.registry.select_cases(suites, {spec.selector})
    f.fixtures.expect_error(function()
        f.fixtures.invoke(f, plans[1], "unused-inputs", spec.inputs)
    end, {"verification-contract takes no external inputs"})
end
