-- Keep the oracle independent of the control fixtures and their input lists.
local runtimes = {
    "wreckshop-worker", "wasmtime", "wasmi", "wasmer", "wasm3", "wasmedge", "wamr",
    "v8", "deno_core", "boa_engine", "rquickjs", "mlua", "rhai", "pyo3"
}

local function dependency_problem(lines)
    local program, runtime
    for _, block in ipairs(lines) do
        -- Accept captured stdout and arrays of Cargo rows without ever treating
        -- a second line as a suffix of the first package.
        local text = block:gsub("\r\n", "\n"):gsub("\n$", "")
        for line in (text .. "\n"):gmatch("([^\n]*)\n") do
            local crate = line:match("^([%w_%-]+) v%d")
            if not crate or line:find("[\r%z]") then return "malformed Cargo dependency row" end
            if crate == "wreckshop" then program = true end
            for _, family in ipairs(runtimes) do
                if crate == family or (crate:sub(1, #family) == family and crate:sub(#family + 1):match("^[-_]")) then
                    runtime = crate
                    break
                end
            end
        end
    end
    if not program then return "dependencies do not list wreckshop" end
    if runtime then return "guest runtime linked: " .. runtime end
end

function dependencies(spec, lines)
    if spec.kind == "dependencies" then
        assert(spec.required == "wreckshop", "wrong dependency root")
        local problem = dependency_problem(lines)
        if problem then raise("%s", problem) end
        return
    end
    assert(not dependency_problem(spec.baseline), "ordinary dependencies refused")
    assert(#spec.reject == #runtimes + 3, "incomplete guest runtime controls")
    local seen = {}
    for _, crate in ipairs(spec.reject) do
        assert(not seen[crate], "duplicate guest runtime control %s", crate)
        seen[crate] = true
        local injected = table.join(spec.baseline, {crate .. " v1.0.0"})
        assert(dependency_problem(injected) == "guest runtime linked: " .. crate, "did not catch %s", crate)
    end
    for _, crate in ipairs(runtimes) do assert(seen[crate], "missing guest runtime control %s", crate) end
    assert(dependency_problem(spec.missing) == "dependencies do not list wreckshop", "missing program not caught")
    for _, separator in ipairs({"\n", "\r\n"}) do
        local baseline = table.concat(spec.baseline, separator) .. separator
        assert(not dependency_problem({baseline}), "multiline dependencies refused")
        assert(dependency_problem({baseline .. "wasmtime v1.0.0" .. separator}) == "guest runtime linked: wasmtime",
               "multiline runtime not caught")
        assert(dependency_problem({baseline .. "  wasmtime v1.0.0"}) == "malformed Cargo dependency row",
               "prefixed dependency not caught")
    end
end

local function names(values)
    local sorted = {}
    for _, name in ipairs(values) do table.insert(sorted, name) end
    table.sort(sorted)
    return table.concat(sorted, ", ")
end

local function exit_problems(result, code, normal)
    assert(result.timed_out == false, "no exit within 60 seconds")
    assert(type(result.remaining) == "table" and type(result.held) == "boolean", "incomplete process observation")
    local issues = {}
    if result.code ~= code then
        table.insert(issues, string.format("exit %s, expected %d", tostring(result.code), code))
    end
    if result.started ~= normal then table.insert(issues, "started " .. tostring(result.started)) end
    if #result.remaining > 0 then table.insert(issues, "remaining " .. names(result.remaining)) end
    if result.held then table.insert(issues, "output held open after exit") end
    return table.concat(issues, "\n")
end

function tree_control(spec, result, counts)
    local key = spec.id == "leftover-process" and "leftover" or "grandchild"
    assert(spec.count == key and spec.held == true and #counts.names > 0, "invalid tree control")
    local expected = "started " .. counts[key] .. "\nremaining " .. names(counts.names) ..
                     "\noutput held open after exit"
    local problems = exit_problems(result, 0, counts.normal)
    assert(problems == expected, "expected %s, observed %s", expected, problems)
end

local function loaded_problem(output, requested)
    local loaded = {}
    for line in output:gmatch("[^\n]+") do
        if line:sub(1, 7) == "loaded " then table.insert(loaded, line:sub(8)) end
    end
    local actual = table.concat(loaded, ", ")
    if actual ~= requested then return "loaded " .. actual .. ", requested " .. requested end
end

local function startup(spec, output, golden)
    local expected = golden
    if spec.guest_free then
        assert(golden:find("^loaded blank\n"), "unexpected blank startup transcript")
        expected = golden:gsub("^loaded blank\n", "loaded movement\n")
    end
    local problem = loaded_problem(output, spec.experience)
    if problem then raise("%s", problem) end
    assert(output == expected, "startup output differs")
    if spec.guest_free then
        assert(spec.requested == "blank" and loaded_problem(output, spec.requested) == spec.caught,
               "movement substituted for blank was not caught")
    end
end

local function catalog(spec, output, inventory)
    local expected = spec.list and table.concat(inventory, "\n") or spec.line
    expected = expected .. "\n"
    local function matches(actual) return actual == expected end
    assert(matches(output), "catalog output differs")
    if spec.drop_first then
        local first, rest = output:match("^([^\n]+)\n(.*)$")
        assert(first == spec.drop_first and not matches(rest), "missing catalog entry was not caught")
    end
end

function program(spec, result, normal, golden, inventory)
    local problems = exit_problems(result, spec.refuse and 1 or 0, normal)
    assert(problems == "", "%s", problems)
    local output = result.stdout:gsub("\r\n", "\n")
    local errors = result.stderr:trim()
    if spec.refuse then
        assert(output == "", "refused command printed stdout")
        assert(type(spec.refuse) == "table" and #spec.refuse > 0, "missing refusal reasons")
        for _, reason in ipairs(spec.refuse) do
            assert(#reason > 0 and errors:find(reason, 1, true), "stderr lacks '%s'", reason)
        end
        return
    end
    assert(errors == "", "unexpected stderr")
    if spec.kind == "startup" then
        startup(spec, output, golden)
    else
        assert(spec.kind == "catalog", "unexpected successful command")
        catalog(spec, output, inventory)
    end
end
