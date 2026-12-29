local json = import("core.base.json",{anonymous=true})

local function write_plan(plan,proof,work,materializer)
    local ordered, inputs = {}, {}
    for _,role in ipairs({"BOriginal","BReplacement"}) do
        local script = materializer.script(plan.scripts[role],3000)
        local file = path.join(work,role .. ".txt")
        io.writefile(file,script,{encoding="binary"})
        inputs[role] = {file=file,sha=hash.sha256(file)}
    end
    local function execute(observe)
        local barrier,crashed,ready = false,false,false
        for _,step in ipairs(plan.steps) do
            local role = step.Role
            if step.Action == "Wait" then
                if not observe(step.Signal) then return "Missing observed rejoin barrier: " .. step.Signal end
                if step.Signal == "host-ready" then ready = true end
                if step.Signal == "original-holds-after-entry" then assert(step.Tick == 94 and ready); barrier=true end
                if step.By then assert(step.By == 210) end
                table.insert(ordered,step.Signal)
            elseif step.Action == "Start" then
                if role == "BReplacement" then
                    assert(barrier and step.Attempt == 2 and step.Player == "B")
                    local gate = crashed and "observed-crash-exit" or "observed-original-still-live"
                    assert(gate == step.After and gate == plan.order[2] and observe(gate))
                    table.insert(ordered,gate)
                end
                if inputs[role] then assert(hash.sha256(inputs[role].file) == inputs[role].sha) end
                table.insert(ordered,"Start " .. role)
            elseif step.Action == "Stop" then
                if step.Mode == "Crash" then
                    assert(role == "BOriginal" and barrier and step.Before == 150)
                    crashed = true
                end
                if step.Mode == "CleanIfRunning" then
                    assert(observe("original-stop-state") == "Exited")
                    table.insert(ordered,"original-stop-state")
                else table.insert(ordered,"Stop " .. role .. " " .. step.Mode) end
            else raise("unknown rejoin action") end
        end
        assert(crashed == (proof == "crash-rejoin-inside-timeout") and ordered[#ordered] == "Stop Host Clean")
    end
    local function observed(signal) return signal == "original-stop-state" and "Exited" or "synthetic" end
    assert(not execute(observed))
    local trace = table.concat(ordered, "|")
    assert(trace:find(plan.order[2] .. "|Start BReplacement",1,true))
    if proof == "crash-rejoin-inside-timeout" then assert(trace:find("Stop BOriginal Crash|observed-crash-exit",1,true))
    else assert(trace:find("original-stop-state",1,true) and not trace:find("Stop BOriginal",1,true)) end
    assert(execute(function() return nil end) == "Missing observed rejoin barrier: host-ready")
    return trace
end

local function receipt(spec,obs,registry,work,data)
    local function save(file,value)
        local p = path.join(work,file .. ".json")
        data.write(p,value)
        return hash.sha256(p)
    end
    local op = spec.change[1]
    local j = obs.journal
    local rows = {json.encode(j.header)}
    for _,r in ipairs(j.rows) do table.insert(rows,json.encode(r)) end
    table.insert(rows,json.encode(j.footer))
    local file = path.join(work,"authority.jsonl")
    local bytes = table.concat(rows,"\n") .. "\n"
    io.writefile(file,bytes,{encoding="binary"})
    local pin = hash.sha256(file)
    local plan = save("materialized-plan",{proofId=spec.proof})
    local collection = {schema=1,complete=op ~= "collection",proof=spec.proof,run="offline-fixture",host=80,anchor=3000,
        registry=registry,plan=plan,journal=pin,native=obs.claim,lifecycle=obs.lifecycle}
    local collectionPin = save("rejoin-collection",collection)
    local launcher = {schemaVersion=1,mode="RejoinVariant",proof=spec.proof,run="offline-fixture",session=77,
        registry=registry,plan=plan,collection=collectionPin,roles={Host=80,B=81,BClean=82}}
    local launcherPin = save("launcher",launcher)
    local resultPin = save("result",{layer="synthetic-rejoin-collection",subject="synthetic",proof=spec.proof,
        launcher=launcherPin,plan=plan,registry=registry,collection=collectionPin,run="offline-fixture",session=77})
    if op == "run" then obs.run = "different-run" end
    if op == "tamper" or op == "journal" then io.writefile(file,bytes .. " \n",{encoding="binary"}) end
    if op == "journal" then pin = hash.sha256(file) end
    local function read(name,expected)
        local source = path.join(work,name .. ".json")
        assert(hash.sha256(source) == expected,"changed " .. name)
        return data.read(source)
    end
    local result = read("result",resultPin)
    local producer = read("launcher",result.launcher)
    local bound = read("rejoin-collection",producer.collection)
    assert(producer.collection == result.collection and producer.plan == result.plan and producer.registry == registry)
    assert(read("materialized-plan",result.plan).proofId == spec.proof)
    if not bound.complete or bound.run ~= producer.run or bound.host ~= producer.roles.Host
        or bound.anchor ~= 3000 or bound.plan ~= producer.plan or bound.registry ~= registry
        or bound.proof ~= producer.proof or producer.proof ~= result.proof then
        return "Collection differs from the completed variant binding"
    end
    if hash.sha256(file) ~= pin then return "terminal journal bytes differ from the reviewed digest" end
    if pin ~= bound.journal then return "Terminal journal differs from the collection digest" end
    if obs.run ~= result.run or obs.proof ~= result.proof or obs.session ~= result.session then
        return "Independent observations differ from the completed variant binding"
    end
    local all = {}
    for line in io.readfile(file,{encoding="binary"}):gmatch("[^\n]+") do table.insert(all,data.decode(line,file)) end
    local last = table.remove(all)
    local first = table.remove(all,1)
    obs.journal = {header=first,rows=all,footer=last}
    obs.claim = bound.native
    obs.lifecycle = bound.lifecycle
end

-- The same codec used for closed evidence must preserve adjacent process IDs
-- even on double-only Lua hosts, including during receipt serialization.
local function identity_control(dir,work,core)
    local identity=import("identity",{rootdir=dir,anonymous=true})
    local data=identity.codec(path.directory(dir),core)
    local raw='{"host":638720000000000001,"process":638720000000000002,"same":638720000000000001,"text":"638720000000000001","huge":9223372036854775808}'
    local read=data.decode(raw,"adjacent process ids")
    assert(read.host==read.same and read.host~=read.process and read.host~=read.text and
        identity.decimal(read.process)=="638720000000000002" and not identity.wide(read.huge))
    local file=path.join(work,"identity-control.json")
    data.write(file,read)
    local replay=data.read(file)
    assert(read.host==replay.host and read.process==replay.process and read.text==replay.text)
end

function prepare(spec,dir,work,data)
    if spec.id=="receipt-complete-concurrent" then identity_control(dir,work,data) end
    local proof = spec.proof
    assert(proof == "crash-rejoin-inside-timeout" or proof == "concurrent-same-player")
    if spec.mode == "dispatch" then return end
    local registry = path.join(dir,"rejoin-plans.json")
    local plan = data.read(registry).Variants[proof]
    local observed = data.read(path.join(dir,proof .. ".json"))
    if spec.mode == "plan" then
        local materializer = import("materialize",{rootdir=path.join(dir,"../plan"),anonymous=true})
        local events = write_plan(plan,proof,work,materializer)
        data.write(path.join(work,"ordered.json"),{proof=proof,events=events})
    elseif spec.mode == "receipt" then
        local refusal = receipt(spec,observed,hash.sha256(registry),work,data)
        if refusal then return refusal end
    else assert(spec.mode == "evidence") end
    data.write(path.join(work,"observed-rejoin.json"),observed)
end
