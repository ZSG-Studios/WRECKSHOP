local function _inputs(mode)
    return {expected = "alpha", mode = mode, token = "original", nested = {values = {"original", "untouched"}}}
end

local function _untouched(f, inputs)
    if inputs.token ~= "original" then raise("Changed caller inputs") end
    f.fixtures.equal_list(inputs.nested.values, {"original", "untouched"}, "nested caller inputs")
end

-- Retain both focused observations, then refuse to certify the incomplete suite.
local function _aggregate_failure(f, full, inputs)
    local first = f.fixtures.plan(f, "alpha/first")
    local second = f.fixtures.plan(f, "alpha/second")
    local reason = f.fixtures.expect_error(function()
        f.fixtures.invoke(f, first, "first", inputs)
    end, {"synthetic refusal"})
    if not reason:find("alpha/first", 1, true) then raise("Missing failed case identity") end
    local passed = f.fixtures.invoke(f, second, "second", inputs)
    local rows = {
        f.data.read(path.join(f.work, "first", "first", "verification.json")),
        f.data.read(path.join(f.work, "second", "second", "verification.json"))
    }
    if rows[1].id ~= "first" or rows[1].file ~= first.cases[1].file or rows[1].result ~= "fail" or
       rows[2].id ~= "second" or rows[2].file ~= passed.cases[1].file or rows[2].result ~= "pass" then
        raise("Expected one failed and one successful case receipt")
    end
    f.fixtures.expect_error(function()
        f.registry.validate(full, {suite = "alpha", scope = "suite", result = "pass", cases = rows})
    end, {"Unexpected, failed or repeated case alpha/first"})
end

function check(f, spec)
    f.fixtures.pair(f)
    local plan = f.fixtures.plan(f, spec.selector)
    local inputs = _inputs(spec.mode)
    local failures = {
        ["throw"] = {"synthetic refusal"},
        ["false"] = {"Expected one true case result for alpha/first"},
        inject = {"Expected one true case result for alpha/first"},
        nonzero = {"Expected one true case result for alpha/first"}
    }
    if failures[spec.mode] then
        f.fixtures.expect_error(function()
            f.fixtures.invoke(f, plan, "refused", inputs)
        end, failures[spec.mode])
    elseif spec.mode == "aggregate" then
        _aggregate_failure(f, plan, inputs)
    else
        local verdict = f.fixtures.invoke(f, plan, "completed", inputs)
        local ids = {}
        for _, row in ipairs(verdict.cases) do
            if row.file ~= "cases/" .. row.id .. ".json" or row.result ~= "pass" then
                raise("The coordinator inferred a case from diagnostic output")
            end
            table.insert(ids, row.id)
        end
        f.fixtures.equal_list(ids, spec.visits, "returned case sequence")
        if spec.mode == "missing" or spec.mode == "duplicate" then
            local invalid = spec.mode == "missing" and {} or {verdict, verdict}
            f.fixtures.expect_error(function() f.registry.validate(plan, invalid) end,
                {"alpha requires one passing suite verdict"})
        elseif spec.mode ~= "sibling-throws" and spec.mode ~= "diagnostic" then
            raise("Unrecognized dispatcher control")
        end
    end
    _untouched(f, inputs)
    f.fixtures.visits(f, "cases.txt", spec.visits)
end

function coordinator(f, spec)
    f.fixtures.pair(f)
    local plan = f.fixtures.plan(f, spec.selector)
    f.fixtures.invoke(f, plan, "baseline", _inputs("normal"))
    local expected = spec.mode == "missing" and "alpha requires one passing case verdict" or
                     "returned 2 values instead of one verdict"
    f.fixtures.expect_error(function()
        f.fixtures.invoke(f, plan, "invalid", _inputs("coordinator-" .. spec.mode))
    end, {expected})
    f.fixtures.visits(f, "coordinators.txt", {spec.selector, spec.selector})
    f.fixtures.visits(f, "cases.txt", {"first", "first"})
end
