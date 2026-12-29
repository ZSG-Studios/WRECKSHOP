-- Synthetic evidence only. No child, clock, network, guest or policy is exercised.
local bytes = import("core.base.bytes", {anonymous = true})

local function resolve(base, field)
    local parent, key
    for name in field:gmatch("[^.]+") do
        parent, key = base, tonumber(name) or name
        assert(type(parent) == "table", "invalid observation path " .. field)
        base = parent[key]
    end
    return parent, key, base
end

-- Changes are closed data operations. They cannot name files, imports or functions.
local function change(base, edit)
    local node, key, current = resolve(base, edit.path)
    local op = edit.op
    if op == "erase" then
        assert(current ~= nil, "missing field before removal: " .. edit.path)
        node[key] = nil
    elseif op == "set" then
        assert(edit.value ~= nil, "missing replacement")
        node[key] = edit.value
    elseif op == "copy" then
        local _, _, source = resolve(base, edit.source)
        assert(source ~= nil, "missing copy source " .. edit.source)
        node[key] = source
    elseif op == "wrap" then
        assert(current ~= nil, "missing scalar " .. edit.path)
        node[key] = {current, edit.extra}
    elseif op == "increment" then
        node[key] = current + 1
    elseif op == "drop" then
        assert(table.remove(current, edit.index), "missing row " .. edit.path)
    elseif op == "append" then
        table.insert(current, edit.value)
    elseif op == "duplicate" then
        assert(current[edit.index], "missing occurrence")
        table.insert(current, current[edit.index])
    elseif op == "flip" then
        node[key] = (current:sub(1,1) == "0" and "1" or "0") .. current:sub(2)
    elseif op == "move" then
        for i = 1, edit.count do
            table.insert(current, edit.before - 1, table.remove(current, edit.start))
        end
        for i, record in ipairs(current) do record.sequence = i end
    else
        raise("unknown encounter change " .. tostring(op))
    end
end

local suites = {
    ["gameplay-contact-denial"] = {script=true, witness=true, ["witness-json"]=true},
    ["gameplay-contact-encounter"] = {cue=true, physical=true, numeric=true},
    ["gameplay-contact-presenter"] = {qpc=true, presenter=true},
    ["gameplay-contact-lifecycle"] = {scenario=true, slot=true, peer=true, caller=true, coverage=true}
}

function check(ctx, row, spec, work)
    assert(suites[ctx.name][spec.mode] and row.id == spec.id, "contact case routed to wrong suite")
    local root = path.join(ctx.root, "tools/pipeline/domains/gameplay/contact")
    local function load_module(name)
        return import(name, {rootdir = root, anonymous = true})
    end
    local plan = load_module("plan")
    local v = plan.vector()
    local script = plan.script(v,1000)
    assert(script == v.script and hash.sha256(bytes.new(script)):upper() == v.scriptSha256, "script bytes differ")
    local m = {v=v, plan=plan, physics=load_module("physical"), order=load_module("order"),
               presenter=load_module("presenter"), lifecycle=load_module("lifecycle")}
    local mode, expect = spec.mode, spec.expect or {}
    if mode == "script" then
        assert(#expect.lines == 12 and plan.script(v, expect.anchor) == table.concat(expect.lines, "\n") .. "\n",
               "12 ordinary targets differ")
        return true
    end
    if mode == "coverage" then return m.lifecycle.coverage(expect) end
    local engine = m.physics
    if mode == "qpc" then engine = m.order
    elseif mode == "presenter" then engine = m.presenter
    elseif suites["gameplay-contact-lifecycle"][mode] then engine = m.lifecycle end
    local data = engine.fixture(m, mode, expect, spec.phase, spec.reopen)
    if spec.refuse then
        assert(type(spec.refuse)=="string" and #spec.refuse > 0, "missing refusal")
        if mode ~= "witness-json" then
            assert(spec.changes and #spec.changes > 0, "absent negative stimulus")
            for _, edit in ipairs(spec.changes) do change(data, edit) end
        end
    else
        assert(spec.expect and not spec.changes, "missing positive expectations")
    end
    local reason, result = engine.review(m, data, mode, expect, spec.phase, spec.reopen)
    if spec.refuse then
        assert(reason == spec.refuse, "expected " .. spec.refuse .. ", got " .. tostring(reason or "accepted"))
    else
        assert(not reason and result, tostring(reason or "missing projection"))
        if mode ~= "witness" and mode ~= "witness-json" and expect.phase ~= "early" then
            assert(result.guest == "Missing-Daybreak" and result.authority == 52, "invalid verdict scope")
        end
        for key, value in pairs(expect) do
            if key == "publish" then
                assert(result.publish[1] == value[1] and result.publish[2] == value[2], "wrong recipient order")
            elseif key ~= "swap" and key ~= "captures" and key ~= "phase" then
                assert(result[key] == value, "contact projection differs at " .. key)
            end
        end
    end
    return true
end
