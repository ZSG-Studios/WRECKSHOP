local json = import("core.base.json",{anonymous=true})

local function write_plan(plan,proof,work,materializer)
    local ordered, inputs = {}, {}
    local moving = proof == "crash-rejoin-moving-owner"
    local crash = moving or proof == "crash-rejoin-inside-timeout"
    assert(not plan.scripts[moving and "BOriginal" or "A"],"passive participant has a script")
    for _,role in ipairs({moving and "A" or "BOriginal","BReplacement"}) do
        local script = materializer.script(plan.scripts[role],3000)
        local file = path.join(work,role .. ".txt")
        io.writefile(file,script,{encoding="binary"})
        inputs[role] = {file=file,sha=hash.sha256(file)}
    end
    local function execute(observe)
        ordered = {}
        local barrier,crashed,ready = false,false,false
        for _,step in ipairs(plan.steps) do
            local role = step.Role
            if step.Action == "Wait" then
                if not observe(step.Signal) then return "Missing observed rejoin barrier: " .. step.Signal end
                if step.Signal == "host-ready" then ready = true end
                if step.Signal == "original-holds-after-entry" then assert(step.Tick == 94 and ready); barrier=true end
                if step.Signal == "variant-a-first-baseline" then
                    assert(crash and role == "A" and ready and step.By == 93)
                    assert(ordered[#ordered] == "Start A")
                elseif step.By then assert(step.By == 210) end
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
        assert(crashed == crash and ordered[#ordered] == "Stop Host Clean")
    end
    local function observed(signal) return signal == "original-stop-state" and "Exited" or "synthetic" end
    assert(not execute(observed))
    local trace = table.concat(ordered, "|")
    assert(trace:find(plan.order[2] .. "|Start BReplacement",1,true))
    if crash then
        assert(trace:find("host-ready|Start A|variant-a-first-baseline|Start BOriginal",1,true))
        assert(trace:find("Stop BReplacement Clean|Stop A Clean|Stop Host Clean",1,true))
        assert(trace:find("Stop BOriginal Crash|observed-crash-exit",1,true))
        local refusal = execute(function(signal)
            if signal ~= "variant-a-first-baseline" then return observed(signal) end
        end)
        assert(refusal == "Missing observed rejoin barrier: variant-a-first-baseline")
        assert(table.concat(ordered,"|") == "Start Host|host-ready|Start A")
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

local function moving_order_control(dir)
    local options = {rootdir=dir,anonymous=true}
    local motion,src = import("review_motion",options),import("sources",options)
    local exit = {exitObservedQpc=100,exitQpcHz=10000000}
    local commit = {kind="laneCommit",tick=3150,sequence=82,preApplyQpc=103,preApplyQpcHz=10000000}
    local effect = {tick=3150,commitRef=82,sequence=83}
    local recipient = {Tick=3150,Publication=81,Commit=82}
    local activation = {tick=3151,sequence=84}
    local baseline = {tick=3151}

    local function moving()
        motion.verify_moving_order(exit,commit,effect,recipient,activation,baseline,src)
    end
    local function refuses(callback,label,reason)
        local ok,err = pcall(callback)
        assert(not ok and tostring(err):find(reason,1,true),label .. ": " .. tostring(err))
    end

    motion.verify_publication_order(80,recipient.Publication,commit.sequence)
    motion.verify_publication_order(nil,recipient.Publication,commit.sequence)
    moving()

    local publication = "state publication outside its adjacent lane commits"
    refuses(function() motion.verify_publication_order(81,81,82) end,
        "publication at previous commit passed",publication)
    refuses(function() motion.verify_publication_order(80,83,82) end,
        "publication after same-tick commit passed",publication)
    recipient.Publication = 83
    refuses(moving,"publication after commit passed moving proof",publication)
    recipient.Publication = 81
    recipient.Commit = 80
    refuses(moving,"publication with wrong lane commit passed",
        "A publication does not match the applied motion lane commit")
    recipient.Commit = 82
    activation.sequence = 83
    refuses(moving,"activation at applied record passed",
        "A motion publication, commit and applied input did not precede fresh activation")
    activation.sequence = 84

    local clock = "missing or mismatched local Windows QPC observations"
    commit.preApplyQpc = nil
    refuses(moving,"missing pre-apply QPC passed",clock)
    commit.preApplyQpc = 103
    commit.preApplyQpcHz = 9999999
    refuses(moving,"different QPC frequencies passed",clock)
    commit.preApplyQpcHz = 10000000

    baseline.tick = 3149
    refuses(moving,"pre-move baseline passed","replacement baseline predates actual A motion")
    baseline.tick = 3151
    moving()

    local lifetime = import("lifetime",options)
    local digest = string.rep("A",64)
    local started,stopped = "2026-12-29T20:00:00.0000000Z","2026-12-29T20:00:02.0000000Z"
    local observer = {Kind="OriginalExited",HasExited=true,Process=19,Role="B",Attempt=1,Pid=37,
        EvidenceId=digest,exitObservedQpc=100,exitQpcHz=10000000}
    local old = {identity=19,pid=37,exitSha256=digest,capture="capture.jsonl",exit=1,birthId="301",exitTime="302",
        startedAt=started,exitedAt=stopped,exitObservedQpc=100,exitQpcHz=10000000}
    exit.schema,exit.capture,exit.pid,exit.code = 1,"capture.jsonl",37,1
    exit.birthId,exit.exitTime,exit.startedAt,exit.exitedAt = "301","302",started,stopped

    local function closed_exit()
        lifetime.moving_exit(observer,exit,old,commit,3000)
    end
    closed_exit()
    local fields = {"exitObservedQpc","exitQpcHz"}
    local exitOrder = "original B exit not independently ordered before moving-owner application"
    for _,key in ipairs(fields) do
        local original = old[key]
        old[key] = nil
        refuses(closed_exit,"missing launcher " .. key .. " passed",exitOrder)
        old[key] = original + 1
        refuses(closed_exit,"changed launcher " .. key .. " passed",exitOrder)
        old[key] = original
    end
    closed_exit()
end

function prepare(spec,dir,work,data)
    if spec.id=="receipt-complete-concurrent" then identity_control(dir,work,data) end
    if spec.id=="receipt-complete-crash" then
        moving_order_control(dir)
        local review = import("review",{rootdir=os.scriptdir(),anonymous=true})
        local reviewed = {ACaptureSha256=string.rep("A",64),ALogSha256=string.rep("B",64)}
        assert(review.require_a_pins(reviewed))
        reviewed.ALogSha256 = nil
        local ok,err = pcall(review.require_a_pins,reviewed)
        assert(not ok and tostring(err):find("missing independent pin ALog",1,true))
    end
    local proof = spec.proof
    assert(proof == "crash-rejoin-inside-timeout" or proof == "concurrent-same-player" or
        (proof == "crash-rejoin-moving-owner" and spec.mode == "plan"))
    if spec.mode == "dispatch" then return end
    local registry = path.join(dir,"rejoin-plans.json")
    local variants = data.read(registry).Variants
    local plan = variants[proof]
    local observed
    if proof~="crash-rejoin-moving-owner" then observed=data.read(path.join(dir,proof .. ".json")) end
    if spec.mode == "plan" then
        local materializer = import("materialize",{rootdir=path.join(dir,"../plan"),anonymous=true})
        local events = write_plan(plan,proof,work,materializer)
        data.write(path.join(work,"ordered.json"),{proof=proof,events=events})
        if proof == "crash-rejoin-inside-timeout" then
            local moving = "crash-rejoin-moving-owner"
            local folder = path.join(work,moving)
            os.mkdir(folder)
            local sequence = write_plan(variants[moving],moving,folder,materializer)
            data.write(path.join(folder,"ordered.json"),{proof=moving,events=sequence})
        end
    elseif spec.mode == "receipt" then
        local refusal = receipt(spec,observed,hash.sha256(registry),work,data)
        if refusal then return refusal end
    else assert(spec.mode == "evidence") end
    if observed then data.write(path.join(work,"observed-rejoin.json"),observed) end
end
