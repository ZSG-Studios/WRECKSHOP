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
