-- Validate the native process streams, not a reconstruction from the Lua impairment model.
local selectors = {
    "cases::identity_and_empty",
    "cases::fixed_seed_and_tie_order",
    "cases::total_loss_leaves_decisions_and_no_deliveries",
    "cases::invalid_configuration_and_duplicate_ids"
}

function select_unit(spec)
    for _, selector in ipairs(selectors) do
        local name = selector:sub(8)
        local id = "unit-" .. name:gsub("_", "-")
        if id == spec.id then
            assert(spec.selector == selector and
                   spec.native_source == "tools/tests/multiplayer/simulator/cases/" .. name .. ".rs" and
                   spec.expected.passed == 1 and spec.expected.filtered == 3, "wrong native selector or source")
            return selector
        end
    end
    raise("unregistered simulator unit")
end

local function lines(text)
    local rows = {}
    for row in text:gmatch("[^\r\n]+") do
        if row:match("%S") then table.insert(rows, row) end
    end
    return rows
end

local function parse(rows, selected)
    local expected = selected and {selected} or selectors
    local count = #expected
    local title = "running " .. count .. (count == 1 and " test" or " tests")
    if #rows ~= count + 2 or rows[1] ~= title then return nil, "wrong libtest block" end
    local passed, filtered, seconds = rows[#rows]:match(
        "^test result: ok%. (%d+) passed; 0 failed; 0 ignored; 0 measured; (%d+) filtered out; finished in ([%d%.]+)s$")
    if tonumber(passed) ~= count or tonumber(filtered) ~= #selectors - count or
       not (seconds:match("^%d+$") or seconds:match("^%d+%.%d+$")) then
        return nil, "wrong libtest totals or filters"
    end
    local wanted, seen, observed = {}, {}, {}
    for _, name in ipairs(expected) do wanted[name] = true end
    local duplicate, missing = false, false
    for index = 1, count do
        local name = rows[index + 1]:match("^test (cases::[a-z0-9_]+) %.%.%. ok$")
        if not name or not wanted[name] then return nil, "unexpected native unit row" end
        if seen[name] then duplicate = true end
        seen[name], observed[index] = true, name
    end
    for name in pairs(wanted) do if not seen[name] then missing = true end end
    if missing and duplicate then return nil, "duplicate and missing unit" end
    if missing or duplicate then return nil, "incomplete native units" end
    return observed
end

function read_units(text, selected)
    local names, reason = parse(lines(text), selected)
    assert(names, reason or "missing unit results")
    return names
end

function duplicate_control(spec, original)
    local rows
    if original then
        rows = lines(original)
    else
        -- Focused reader-only control, no native credit.
        rows = {"running 4 tests"}
        for _, name in ipairs(selectors) do table.insert(rows, "test " .. name .. " ... ok") end
        table.insert(rows, "test result: ok. 4 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s")
    end
    assert(parse(rows), "invalid control input")
    rows[spec.replaceRow + 1] = rows[spec.repeatRow + 1]
    local accepted, refusal = parse(rows)
    assert(not accepted and refusal == spec.refusal, "wrong native unit control outcome")
    return {refusal = refusal, observedBlock = original ~= nil}
end

local function report(raw, command, data)
    if raw:sub(-1) ~= "\n" then return nil, "Simulator " .. command .. " output is missing the final newline." end
    local value = data.decode(raw, "simulator " .. command)
    if not data.is_object(value) then return nil, "Simulator " .. command .. " did not produce one JSON object." end
    return value
end

local function profile(value, oracle, name, data, common)
    assert(name == "baseline" or name == "seeded", "unknown simulator profile")
    assert(data.is_object(value.baseline) and data.is_object(value.seeded), "missing simulator profiles")
    local keys = 0
    for key in pairs(value) do keys = keys + 1 end
    assert(keys == 5 and value.name == oracle.name and value.version == oracle.version and
           value.schemaVersion == oracle.schemaVersion, "simulator identity or schema differs")
    if not data.is_object(value[name].config) then return nil, name .. " config must be one object." end
    common.compare(data, value[name], oracle[name], name)
    return true
end

function check_command(spec, raw, oracle, data, common)
    if spec.command == "unsupported" then
        assert(spec.exitCode == 2 and raw == "" and spec.expected.stdout == "", "unsupported command returned output")
        return
    end
    local value, problem = report(raw, spec.command, data)
    assert(value, problem or "missing simulator report")
    if spec.command == "identity" then
        common.compare(data, value, spec.expected, "simulator identity")
        return
    end
    assert(spec.oracle == "qa4.json" and spec.command == "self-test", "wrong self-test oracle")
    local accepted, reason = profile(value, oracle, spec.profile, data, common)
    assert(accepted, reason or "missing simulator witness")
    if spec.operation == "witness" then return end
    if spec.mutation == "wrap-report" then
        accepted, reason = report("[" .. raw .. "]\n", spec.command, data)
    elseif spec.mutation == "strip-newline" then
        accepted, reason = report(raw:gsub("[\r\n]+$", ""), spec.command, data)
    elseif spec.mutation == "wrap-config" then
        value.seeded.config = data.array({value.seeded.config})
        accepted, reason = profile(value, oracle, spec.profile, data, common)
    else
        raise("unknown simulator reader control")
    end
    assert(not accepted and reason == spec.refusal, "wrong simulator refusal " .. tostring(reason))
    return reason
end
