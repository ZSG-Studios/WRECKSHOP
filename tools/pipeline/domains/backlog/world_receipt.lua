-- N5 exercises the real completion path in six independent directories.
-- A written failure and a failing call are both required.
local function present(value)
    return type(value) == "string" and value:find("%S") and not value:match("^missing:")
end

local function valid_map(values)
    if type(values) ~= "table" or table.empty(values) then return false end
    for _, value in pairs(values) do if not present(value) then return false end end
    return true
end

local function counts(record)
    local summary = {expected = #record.expected, executed = 0, passed = 0, failed = 0}
    local wanted, problems = {}, {}
    for _, code in ipairs(record.expected) do
        if wanted[code] then table.insert(problems, "results: repeated case " .. code) end
        wanted[code] = true
        if not record.cases[code] then table.insert(problems, "results: missing case " .. code) end
    end
    for code, verdict in pairs(record.cases) do
        if not wanted[code] then table.insert(problems, "results: extra case " .. code) end
        summary.executed = summary.executed + 1
        if verdict == "pass" then
            summary.passed = summary.passed + 1
        else
            summary.failed = summary.failed + 1
            table.insert(problems, "results: failed case " .. code)
        end
    end
    record.counts = summary
    return problems
end

function complete(common, file, record)
    local problems = counts(record)
    local function require_field(ok, name)
        if not ok then table.insert(problems, "Receipt lacks a required field: " .. name) end
    end
    require_field(#record.expected > 0, "expected")
    require_field(present(record.build.compiler), "build.compiler")
    require_field(present(record.build.linker), "build.linker")
    require_field(valid_map(record.build.artifacts), "build.artifacts")
    require_field(#record.inputPaths > 0 and valid_map(record.inputs), "inputs")
    record.result, record.exitCode = record.diagnostic and "diagnostic" or "pass", 0
    if #problems > 0 then record.result, record.exitCode, record.error = "fail", 1, table.concat(problems, "; ") end
    common.write_json(file, record)
    if record.error then raise("%s", record.error) end
end

function partial(common, file, record, status, message)
    record.finished = os.time()
    record.problems = counts(record)
    record.result, record.error, record.exitCode = status, message, 1
    common.write_json(file, record)
end

function controls(ctx, common, spec, directory, all)
    local expected_error = {
        missing = "results: missing case 0A-EXTRA",
        compiler = "Receipt lacks a required field: build.compiler",
        linker = "Receipt lacks a required field: build.linker",
        artifacts = "Receipt lacks a required field: build.artifacts",
        inputs = "Receipt lacks a required field: inputs"
    }
    local results = {}
    for name in spec.controls:gmatch("[^,]+") do
        assert(not ctx.cancelled(), "receipt control cancelled")
        local record = {suite = ctx.name, fixture = name, expected = {}, cases = {},
                        build = {compiler = "stand-in", linker = "stand-in", artifacts = {binary = "stand-in"}},
                        inputPaths = {"stand-in"}, inputs = {fixture = "stand-in"}}
        for _, code in ipairs(all) do
            table.insert(record.expected, code)
            record.cases[code] = "pass"
        end
        if name == "missing" then table.insert(record.expected, "0A-EXTRA")
        elseif name == "inputs" then record.inputs = {}
        elseif name == "artifacts" then record.build.artifacts.binary = "missing: control"
        elseif name == "compiler" or name == "linker" then record.build[name] = "missing: control" end
        local file = path.join(directory, "n5-" .. name, "result.json")
        local threw = false
        try {
            function () complete(common, file, record) end,
            catch {function () threw = true end}
        }
        local saved, reason = common.read_json(file), expected_error[name]
        assert(saved.fixture == name and saved.result == (reason and "fail" or "pass") and
               saved.exitCode == (reason and 1 or 0) and saved.error == reason and threw == (reason ~= nil)
               and saved.counts.executed == 35 and saved.counts.passed == 35 and
               saved.counts.expected == (name == "missing" and 36 or 35), "wrong N5 verdict for " .. name)
        results[name] = common.sha256(file)
    end
    return results
end
