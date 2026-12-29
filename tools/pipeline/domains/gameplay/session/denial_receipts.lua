-- Public evidence pointers only. This reader never opens a control channel.
local identity = import("identity",{rootdir=os.scriptdir(),anonymous=true})
local definitions = {
    {"addon-disabled",1120,"nativeHostOperation"},
    {"movement-denied",1200,"nativeHostOperation"},
    {"position-hidden",1280,"nativeHostOperation"},
    {"contact-hidden",1360,"nativeHostOperation"},
    {"grants-restored",1440,"nativeHostOperation"},
    {"expired-generation",1520,"armedHostValidatorFixture"},
    {"bad-second-command",1600,"armedHostValidatorFixture"},
    {"bad-worker-reply",1680,"armedHostValidatorFixture"},
    {"worker-interrupted",1760,"armedOwnedWorkerLoss"},
    {"fresh-worker-control",1840,"recoveryReady"}
}

local function pointer(s, c, i, step)
    assert(type(c.receiptPath) == "string" and s.src.positive(c.tick), "Untyped AddonDenial receipt")
    local directory, ordinal = c.receiptPath:match("^([a-z0-9%-]+)/control%-([1-9]%d*)%.json$")
    local suffix = directory and directory:match("^connection%-evidence%-([a-f0-9]+)$")
    assert((directory == "connection-evidence" or (suffix and #suffix == 32)) and ordinal == tostring(i)
        and s.src.pin(c.receiptSha256) and c.evidenceId == c.receiptPath .. "@" .. c.receiptSha256,
        "AddonDenial receipt path or digest differs")
    local host = s.host
    assert(c.scope == definitions[i][3] and c.nativeEvidenceId == "host-control-"..identity.decimal(host.pid).."-"..i.."-"..identity.decimal(c.tick)
        and c.role == "Host" and c.attempt == host.attempt and c.process == host.identity and c.serverPid == host.pid
        and c.requestOrdinal == i and c.beforeTick == step.BeforeTick
        and s.src.positive(c.notBeforeTick) and c.tick >= c.notBeforeTick and c.tick < c.beforeTick
        and c.beforeTick <= s.ticks[c.name], "Unbound or out-of-window AddonDenial receipt " .. c.name)
end

local function outcomes(s, indexed)
    local seen = {}
    for line_no,line in ipairs(s.src.lines(s.read(s.host.stderr))) do
        if line:find("host_validator_fixture ",1,true) == 1 then
            local name,tick,target,seq = line:match("^host_validator_fixture control=(expired%-generation) " ..
                "tick=([1-9]%d*) target=([1-9]%d*) sequence=([1-9]%d*) refusal=Some%(Stale%)$")
            local request
            if not name then
                name,tick,request = line:match("^host_validator_fixture control=([a-z%-]+) " ..
                    "tick=([1-9]%d*) request=([1-9]%d*) refusal=Reply unchanged=true$")
                assert(name == "bad-second-command" or name == "bad-worker-reply", "Malformed Host refusal observation")
            end
            local c = s.controls[name]
            local id = request and ("worker/" .. request) or (name .. "/" .. seq)
            local event = {control=name, line=line_no, tick=tonumber(tick), refusal=request and "Reply" or "Stale"}
            assert(not seen[id] and s.src.positive(event.tick) and event.tick >= c.tick and event.tick <= s.ticks[name],
                "Repeated or out-of-window Host refusal")
            seen[id] = true
            if request then
                event.requestId = s.data.decode(request,"Host refusal request ID")
                assert(s.src.positive(event.requestId) and s.src.positive(c.workerIncarnation), "Invalid Host refusal request identity")
                local exchange = s.exchanges[identity.decimal(c.workerIncarnation) .. "/" .. identity.decimal(event.requestId)]
                assert(exchange and exchange.tick == event.tick
                    and exchange.outcome == "reply" and exchange.returnedRequestId == event.requestId
                    and exchange.returnedIncarnation == exchange.incarnation, "Missing original exchange for Host refusal")
                event.workerExchangeSequence = exchange.sequence
            else
                event.inputSequence, event.targetTick = tonumber(seq), tonumber(target)
                assert(s.src.positive(event.inputSequence) and s.src.positive(event.targetTick)
                    and event.targetTick >= c.notBeforeTick and event.targetTick <= s.ticks[name], "Invalid stale target")
            end
            table.insert(indexed[name].observations,event)
        end
    end
end

function join(s)
    local plan = s.plan
    assert(s.data.is_array(plan.Steps) and #plan.Steps == 46 and s.data.is_array(plan.ProtectedControls)
        and #plan.ProtectedControls == #definitions and s.data.is_array(s.launcher.controls)
        and #s.launcher.controls == #definitions, "Original AddonDenial operation inventory differs")
    local out, indexed = s.data.array(), {}
    for _,c in ipairs(s.launcher.controls) do
        assert(not s.controls[c.name], "Duplicate AddonDenial receipt")
        s.controls[c.name] = c
    end
    for _,step in ipairs(plan.Steps) do
        if step.Action == "Control" then
            local i = #out+1
            local def = definitions[i]
            assert(def and step.Control == def[1] and plan.ProtectedControls[i] == def[1] and step.Role == "Host"
                and step.Provider == "Daybreak" and step.BeforeTick == s.anchor + def[2], "Original control fence differs")
            local c = s.controls[def[1]]
            assert(c and plan.Signals[c.name].Tick == s.ticks[c.name], "Missing or mistimed AddonDenial receipt")
            pointer(s,c,i,step)
            local entry = {control=c.name,scope=c.scope,receiptSha256=c.receiptSha256,hostProcess=s.host.identity,
                receiptOrdinal=c.requestOrdinal,armedTick=c.tick,observations=s.data.array()}
            indexed[c.name] = entry
            table.insert(out,entry)
        end
    end
    assert(#out == #definitions and out[5].armedTick > s.deadline and out[5].armedTick < s.anchor+1440,
           "Missing or mistimed original AddonDenial restoration")
    outcomes(s,indexed)
    return out
end
