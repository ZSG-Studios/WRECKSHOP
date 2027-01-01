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
    ["gameplay-contact-presenter"] = {qpc=true, presenter=true, ["presenter-native"]=true},
    ["gameplay-contact-lifecycle"] = {scenario=true, slot=true, peer=true, caller=true, coverage=true}
}

-- The presenter lines are the files the client's Rust test compares with its formatter.
-- The client logs and the supervisor side of the join are synthetic.
local function presenter_native(ctx, spec)
    local data = import("data", {rootdir=path.join(ctx.root, "tools/pipeline/core"), anonymous=true})
    local sources = import("sources", {rootdir=path.join(ctx.root, "tools/pipeline/domains/gameplay/session"), anonymous=true})
    local presenter = import("presenter", {rootdir=path.join(ctx.root, "tools/pipeline/domains/gameplay/contact"), anonymous=true})
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local function emitted(role)
        local file = path.join(ctx.root, "game/client/play/cases/presenter_order/presenter_" .. role .. ".txt")
        local payload = io.readfile(file, {encoding="binary"}):match("^client_d29_presenter_v1 ([^\n]+)\n$")
        return data.decode(assert(payload, "expected one presenter line in " .. file), file)
    end
    local function observation(epoch, tick, owner, revision, baseline)
        return string.format("client_observation local_us=1 epoch=%d tick=%d body_id=17 position_mm=[-100, 0, 0] " ..
            "owner=%s revision=%d contacts=0 baseline=%s", epoch, tick, owner, revision, tostring(baseline))
    end
    local logs = {
        A = {observation(1, 695, "None", 2, true), "client_view phase=movement local_us=2 epoch=1 tick=695 body_id=17",
             observation(1, 1024, "None", 2, false),
             "client_input local_us=3 epoch=1 sequence=1 confirmed_tick=1024 target_tick=1030 action=take"},
        B = {observation(2, 1024, "Some(301)", 3, true), "client_view phase=movement local_us=2 epoch=2 tick=1024 body_id=17"}
    }
    local function reference(name)
        return {DomainRef="domain", StreamRef=name, SampleRef=name .. "-sample", RecordRef=name .. "-record", Line=1}
    end
    local clients, cards, children = {}, {}, {Host={Process=9, NativePid=9}}
    for i, role in ipairs({"A", "B"}) do
        local client = sources.client(logs[role], data)
        client.presenter = emitted(role:lower())
        clients[role] = client
        children[role .. ":1"] = {Process=10 + i, NativePid=10 + i}
        cards[role] = {SlotReviewRef="review", SlotWitnessRef="witness", Slot=i, Player=i, Participant=role .. ":1",
                       StreamRef=role, Complete=true, Lost=0, ObservedInputCount=#client.inputs,
                       Baseline=reference(role .. "-baseline")}
    end
    cards.A.FirstOffer = reference("A-offer")
    cards.A.FirstOffer.Line = 4
    local evidence = {
        scenario = {Selection={Run=81, Session=82, WindowsInstance=99}},
        joined = {Lifetime={Children=children},
                  Inputs={Baselines={{BodyId="17"}, {BodyId="17"}},
                          Evidence={QpcOrder={A=cards.A, B=cards.B, Domain={Frequency=10000000}}}}},
        clients = clients
    }
    if spec.refuse then
        assert(type(spec.refuse)=="string" and #spec.refuse > 0, "missing refusal")
        assert(spec.changes and #spec.changes > 0, "absent negative stimulus")
        for _, edit in ipairs(spec.changes) do change(evidence, edit) end
    else
        assert(spec.expect and not spec.changes, "missing positive expectations")
    end
    local passed, failure = pcall(presenter.native, data, evidence.scenario, evidence.joined, evidence.clients)
    if spec.refuse then
        assert(not passed and tostring(failure):find(spec.refuse, 1, true),
               "expected " .. spec.refuse .. ", got " .. tostring(failure or "accepted"))
        return true
    end
    assert(passed, tostring(failure))
    local order = evidence.joined.Inputs.Evidence.QpcOrder
    assert(order.A.FirstOffer.Sequence == spec.expect.sequence and
           order.A.FirstOffer.TargetTick == spec.expect.targetTick and
           order.A.FirstOffer.ScriptSha256 == spec.expect.scriptSha256 and
           order.A.Baseline.Tick == spec.expect.baselineA and order.B.Baseline.Tick == spec.expect.baselineB and
           order.B.FirstOfferCount == 0, "joined presenter order differs")
    return true
end

function check(ctx, row, spec, work)
    assert(suites[ctx.name][spec.mode] and row.id == spec.id, "contact case routed to wrong suite")
    if spec.mode == "presenter-native" then return presenter_native(ctx, spec) end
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
            elseif key == "clientCueReferences" then
                assert(result.cues[2].Role == "A:1" and result.cues[2].SourceRef == value.A,
                       "original A cue capture reference differs")
                assert(result.cues[3].Role == "B:1" and result.cues[3].SourceRef == value.B,
                       "original B cue capture reference differs")
            elseif key ~= "swap" and key ~= "captures" and key ~= "phase" then
                assert(result[key] == value, "contact projection differs at " .. key)
            end
        end
    end
    return true
end
