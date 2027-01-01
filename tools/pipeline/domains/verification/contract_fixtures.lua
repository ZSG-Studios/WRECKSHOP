-- All synthetic declarations, evidence and mutated sources stay under one case.
function context(ctx, directory, modules)
    return {
        ctx = ctx, work = directory, root = path.join(directory, "repository"),
        suites = path.join(directory, "repository", "tools", "tests", "suites"),
        runner = modules.runner, registry = modules.registry, data = modules.data, fixtures = modules.fixtures
    }
end

function expect_error(action, fragments)
    local message
    try {
        function() action() end,
        catch { function(err) message = tostring(err) end }
    }
    if not message or message == "" then raise("Expected the invalid request to be rejected") end
    local lower = message:lower()
    for _, fragment in ipairs(fragments) do
        if lower:find(fragment:lower(), 1, true) then return message end
    end
    raise("Unexpected refusal: " .. message)
end

-- expect_error accepts any fragment. This refusal must carry every one.
function expect_all(action, fragments)
    local message = expect_error(action, fragments)
    local lower = message:lower()
    for _, fragment in ipairs(fragments) do
        if not lower:find(fragment:lower(), 1, true) then raise("Unexpected refusal: " .. message) end
    end
    return message
end

function equal_list(actual, expected, label)
    if type(actual) ~= "table" or #actual ~= #expected then raise("Wrong count for " .. label) end
    for i, value in ipairs(expected) do
        if actual[i] ~= value then raise("Wrong " .. label .. " at " .. i) end
    end
    for key in pairs(actual) do
        if type(key) ~= "number" or expected[key] == nil then raise("Unexpected " .. label) end
    end
end

function declare(f, name, ids, omit, prepare)
    local dir = path.join(f.suites, name)
    os.mkdir(path.join(dir, "cases"))
    local descriptor = {schema = 1, name = name, coordinator = "run.lua", cases = f.data.array()}
    if omit ~= "run.lua" then
        os.cp(path.join(f.ctx.suite_dir, "fixture.lua"), path.join(dir, "run.lua"))
    end
    for _, id in ipairs(ids) do
        local relative = "cases/" .. id .. ".json"
        table.insert(descriptor.cases, {id = id, file = relative})
        if omit ~= relative then f.data.write(path.join(dir, relative), {id = id, suite = name}) end
    end
    if prepare then prepare(descriptor) end
    f.data.write(path.join(dir, "suite.json"), descriptor)
    return descriptor
end

function pair(f, omit, prepare)
    local alpha = declare(f, "alpha", {"first", "second"}, omit, prepare)
    declare(f, "beta", {"first", "second"})
    return alpha
end

-- A required suite that lost its manifest is missing, not merely unported.
function lost_manifest(f)
    pair(f)
    local required = f.data.array()
    table.insert(required, "alpha")
    table.insert(required, "beta")
    f.data.write(path.join(f.root, "tools", "tests", "expected.json"),
                 {RequiredSuites = required, RegisteredCounts = {alpha = 2, beta = 2}})
    os.mkdir(path.join(f.suites, "gamma", "cases"))
    os.rm(path.join(f.suites, "alpha", "suite.json"))
    local suites, pending = f.registry.discover(f.root, true)
    if #suites ~= 1 or suites[1].name ~= "beta" or #pending ~= 2 or
       pending[1].name ~= "alpha" or pending[1].reason ~= "missing" or
       pending[2].name ~= "gamma" or pending[2].reason ~= "unported" then
        raise("Required suite without suite.json was not reported missing")
    end
end

function discover(f)
    local suites, pending = f.registry.discover(f.root)
    if #pending ~= 0 or #suites ~= 2 or suites[1].name ~= "alpha" or suites[2].name ~= "beta" then
        raise("Expected exactly alpha and beta in the direct fixture inventory")
    end
    return suites
end

function plan(f, selector)
    local plans = f.registry.select_cases(discover(f), {selector})
    if #plans ~= 1 then raise("Expected exactly one selection for " .. selector) end
    return plans[1]
end

function options(f, label, inputs)
    local out = path.join(f.work, label)
    if os.isdir(out) then raise("Reused synthetic batch directory") end
    os.mkdir(out)
    return {
        root = f.ctx.root, host = f.ctx.host, target = f.ctx.target,
        host_arch = f.ctx.host_arch, target_arch = f.ctx.target_arch,
        offline = true, work_dir = out, inputs = inputs,
        cancelled = f.ctx.cancelled
    }
end

function invoke(f, plan, label, inputs)
    local ctx = options(f, label, inputs)
    ctx.name, ctx.scope, ctx.selector = plan.name, plan.scope, plan.selector
    ctx.coordinator, ctx.suite_dir = plan.coordinator, plan.suite_dir
    ctx.cases = f.registry.copy(plan.cases)
    local verdict = f.runner.invoke(ctx)
    f.registry.validate(plan, verdict)
    return verdict
end

function visits(f, filename, expected)
    local source = path.join(f.suites, filename)
    if #expected == 0 then
        if os.isfile(source) then raise("Unexpected dispatch to a cancelled or refused request") end
        return
    end
    local actual = {}
    for line in io.readfile(source):gmatch("[^\r\n]+") do table.insert(actual, line) end
    equal_list(actual, expected, filename)
end
