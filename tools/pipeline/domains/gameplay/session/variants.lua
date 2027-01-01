-- Deterministic offline replay. Process identities and observation times are fixture values.
local function positive(v)
    return type(v) == "number" and v > 0 and v % 1 == 0
end

local function same(left, right)
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for k,v in pairs(left) do if not same(v, right[k]) then return false end end
    for k in pairs(right) do if left[k] == nil then return false end end
    return true
end

local function frame()
    return {Process=32, Attempt=2, EvidenceId="replacement-frame-42-line-5", Frame=42, Epoch=702,
            BaselineTick=809, Tick=809, BaselineLine=2, ExtractionLine=4, ReadbackLine=5}
end

local function observe(rows, kind, at, fields)
    fields.Kind, fields.Order, fields.At = kind, #rows+1, at
    table.insert(rows, fields)
end

local function observer_result(rows, reference, crash)
    local kinds = crash and {"OriginalExited","ReplacementStarting","FrameJoined"} or {"FrameJoined","OriginalLive"}
    if #rows ~= #kinds then return "Missing rejoin observer rows" end
    local previous = 0
    for index,row in ipairs(rows) do
        if row.Kind ~= kinds[index] or row.Order ~= index or not positive(row.At) or row.At <= previous then
            return "Invalid rejoin observer order"
        end
        previous = row.At
        if row.Kind == "FrameJoined" then
            if row.Process ~= 32 or reference.Process ~= 32 or reference.Attempt ~= 2 or not reference.EvidenceId
                or row.EvidenceId ~= reference.EvidenceId then return "Rejoin frame binding differs" end
            for _,key in ipairs({"Frame","Epoch","BaselineTick","Tick","BaselineLine","ExtractionLine","ReadbackLine"}) do
                if not positive(row[key]) or row[key] ~= reference[key] then return "Rejoin frame binding differs" end
            end
            if row.BaselineLine >= row.ExtractionLine or row.ExtractionLine >= row.ReadbackLine then
                return "Rejoin frame binding differs"
            end
        elseif row.Process ~= 31 then return "Wrong original observer instance"
        elseif row.Kind ~= "ReplacementStarting" and row.HasExited ~= crash then return "Original lifetime not observed" end
    end
    return "pass"
end

local function observer_case(crash, change, null)
    local rows = {}
    if crash then
        observe(rows,"OriginalExited",98,{Process=31, HasExited=true})
        observe(rows,"ReplacementStarting",99,{Process=31})
    end
    observe(rows,"FrameJoined",100,frame())
    if not crash then observe(rows,"OriginalLive",101,{Process=31, HasExited=false}) end
    assert(observer_result(rows,frame(),crash) == "pass", "Unmodified observer failed")
    local key, value = change[1], change[2]
    if key == "rows" then
        if value == "missing" then table.remove(rows,2)
        else assert(value == "reverse"); rows[1], rows[2] = rows[2], rows[1] end
    elseif key == "HasExited" then
        if value == "missing" then value = null end
        rows[crash and 1 or 2].HasExited = value
    elseif key == "Frame" then rows[1].Frame = value
    elseif key == "At" or key == "Process" then rows[2][key] = value
    else assert(key == nil, "Unknown observer change") end
    return observer_result(rows,frame(),crash), rows
end

local function materialize(plan, proof, anchor)
    local out = {AnchorTick=anchor, ProofId=proof, TimeoutSeconds=10, Steps={}, Inputs={}}
    for role, blocks in pairs(plan.scripts) do
        local inputs, previous = {}, anchor
        for _,b in ipairs(blocks) do
            local count = b.Count or 1
            assert(positive(b.Tick) and b.Tick >= 6 and positive(count) and count <= 20
                and (b.Action == "right" or b.Action == "left" or (b.Action == "take" and count == 1)
                    or (proof == "crash-rejoin-moving-owner" and role == "A" and b.Action == "release" and count == 1)))
            for n = 0,count-1 do
                local target = anchor+b.Tick+n
                assert(target > previous, "Rejoin input targets out of order")
                table.insert(inputs,{send=target-6, target=target, action=b.Action})
                previous = target
            end
        end
        out.Inputs[role] = inputs
    end
    for _,step in ipairs(plan.steps) do
        local item = {}
        for key,v in pairs(step) do
            if key == "Tick" or key == "By" or key == "Before" then
                assert(positive(v))
                item[key == "Tick" and key or key.."Tick"] = anchor+v
            else item[key] = v end
        end
        table.insert(out.Steps,item)
    end
    return out
end

local function journal(null, at_expiry, closed)
    local rows = {
        {kind="authorityCapture", schemaVersion=1, runId=122, sessionId=122, process=22},
        {kind="admittedPeer", sequence=1, tick=680, peer=501, epoch=701, player=40, elapsedNs=20,
            clockInstance=4, clockEpoch=5, nativePoint={kind="event-point", bits="4010000000000000",
                clockInstance=4, clockEpoch=5, retirementRef=null}},
        {kind="retiredPeer", sequence=2, tick=806, peer=501, epoch=701, player=40, elapsedNs=700,
            reason="replacement", timeoutSeconds=10, oldExpiryNs=null, nativeSnapshot={kind="in-force-at-retirement", timerState="active",
                deadlineBits="4024000000000000", clockInstance=4, clockEpoch=5},
            nativePoint={kind="event-point", bits="4022000000000000", clockInstance=4, clockEpoch=5}},
        {kind="admittedPeer", sequence=3, tick=807, peer=502, epoch=702, player=40, elapsedNs=750,
            clockInstance=4, clockEpoch=5, nativePoint={kind="event-point", retirementRef=2, clockInstance=4,
                clockEpoch=5, bits=at_expiry and "4024000000000000" or "4023FFFFFFFFFFFF"}}
    }
    if closed then
        table.insert(rows,{kind="hostStop", sequence=4, tick=900, appExitCode=0})
        table.insert(rows,{kind="end", complete=true, stopComplete=true, written=4, attempted=4,
                           droppedRecords=0, incompleteTicks=0, workerTelemetryDrops=0, lastTick=900})
    end
    return rows
end

-- Unsigned fixed-width hex has exact binary64 order for finite nonnegative values.
local function bits(raw)
    assert(type(raw) == "string" and #raw == 16 and raw:match("^[0-9A-F]+$") and raw < "7FF0000000000000",
           "Invalid native clock point")
    return raw
end

local function authority(rows, null, held, deadline, presentation, closed)
    local h, old, retired, new = rows[1], rows[2], rows[3], rows[4]
    assert(h.kind == "authorityCapture" and h.schemaVersion == 1 and h.process == 22 and h.runId == 122
        and h.sessionId == 122 and #rows == (closed and 6 or 4))
    for index = 2,closed and 5 or 4 do assert(rows[index].sequence == index-1, "Host journal gap") end
    if closed then
        local stop, footer = rows[5], rows[6]
        assert(stop.kind == "hostStop" and stop.appExitCode == 0 and stop.tick >= presentation.Tick
            and footer.kind == "end" and footer.complete == true and footer.stopComplete == true
            and footer.lastTick == stop.tick and footer.written == stop.sequence and footer.attempted == footer.written
            and footer.droppedRecords == 0 and footer.incompleteTicks == 0 and footer.workerTelemetryDrops == 0)
    end
    assert(old.kind == "admittedPeer" and old.epoch == 701 and old.player == 40 and old.peer == 501
        and retired.kind == "retiredPeer" and retired.peer == old.peer and retired.epoch == old.epoch
        and retired.player == old.player and retired.reason == "replacement" and retired.timeoutSeconds == 10
        and retired.oldExpiryNs == null
        and new.kind == "admittedPeer" and new.epoch == presentation.Epoch and new.epoch > old.epoch
        and new.player == old.player and new.peer == 502 and new.peer ~= old.peer
        and old.tick <= held and held <= retired.tick and retired.tick <= new.tick and new.tick <= deadline
        and new.tick <= presentation.BaselineTick and old.elapsedNs <= retired.elapsedNs and retired.elapsedNs <= new.elapsedNs,
        "Rejoin authority binding differs")
    local snap, r, a = retired.nativeSnapshot, retired.nativePoint, new.nativePoint
    for _,v in ipairs({old, old.nativePoint, new, snap, r, a}) do
        assert(v.clockInstance == 4 and v.clockEpoch == 5, "Rejoin clock differs")
    end
    assert(snap.kind == "in-force-at-retirement" and snap.timerState == "active"
        and old.nativePoint.kind == "event-point" and old.nativePoint.retirementRef == null
        and r.kind == "event-point" and a.kind == "event-point" and a.retirementRef == retired.sequence)
    local expiry, retire, activate = bits(snap.deadlineBits), bits(r.bits), bits(a.bits)
    assert(bits(old.nativePoint.bits) <= retire)
    if retire > activate or activate >= expiry then return "before expiry" end
    return "pass", {Schema=2, Domain="native-binary64-seconds", OriginalRef=old.sequence,
        RetirementRef=retired.sequence, AdmissionRef=new.sequence, DeadlineBits=expiry,
        RetirementBits=retire, AdmissionBits=activate}
end

-- Exercise the closed reader against independently constructed original
-- points. Keep the claimed replacement bits consistent for the expiry control.
local function clock_controls(null,held,cutoff)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local options={rootdir=os.scriptdir(),anonymous=true}
    local live=import("review_motion",options)
    local src=import("sources",options)
    local rows=journal(null,false,true)
    local outcome,claim=authority(rows,null,held,cutoff,frame(),true)
    assert(outcome=="pass")
    local expiry={Binding={OldPeer=501,NewPeer=502,OldEpoch=701,NewEpoch=702,Player=40,
        ClockInstance=4,ClockEpoch=5},Claim=claim}
    local snapshot=rows[3].nativeSnapshot
    assert(live.verify_native(expiry,rows[2],rows[3],rows[4],src))
    snapshot.lastReceiveBits="0000000000000000"
    local function inspect()
        return live.verify_native(expiry,rows[2],rows[3],rows[4],src,true)
    end
    local function reject(target,key,value,reason)
        local before=target[key]
        target[key]=value
        local ok,err=pcall(inspect)
        target[key]=before
        assert(not ok and tostring(err):find(reason,1,true),"missing native refusal for "..key)
    end
    local passed,timer=inspect()
    assert(passed and timer.LastReceiveBits=="0000000000000000")
    reject(snapshot,"lastReceiveBits",nil,"missing native last receive")
    reject(snapshot,"lastReceiveBits","4023000000000000","native last receive out of order")
    reject(snapshot,"lastReceiveBits","3FF0000000000000","native last receive disagrees with expiry")
    reject(rows[3],"timeoutSeconds",11,"wrong replacement timeout")
    reject(rows[3],"oldExpiryNs",rows[4].elapsedNs,"contradictory elapsed expiry")
    reject(rows[3],"peer",502,"wrong replacement lineage")
    reject(rows[2].nativePoint,"clockEpoch",6,"unrelated clock")
    reject(rows[4],"clockInstance",8,"unrelated clock")
    reject(rows[2].nativePoint,"retirementRef",2,"unexpected retirement reference")
    reject(rows[2].nativePoint,"bits","4023000000000000","out of order")
    reject(rows[2],"elapsedNs",701,"out of order")
    claim.AdmissionBits=claim.DeadlineBits
    reject(rows[4].nativePoint,"bits",claim.DeadlineBits,"outside exclusive native timeout")
end

local function check_inputs(plan, crash)
    local moving = plan.ProofId == "crash-rejoin-moving-owner"
    local owner = moving and "A" or "BOriginal"
    local original, replacement = plan.Inputs[owner], plan.Inputs.BReplacement
    for role in pairs(plan.Inputs) do
        assert(role == owner or role == "BReplacement", "Unexpected rejoin input sender")
    end
    assert(#original == (moving and 23 or crash and 21 or 22) and #replacement == 2
        and #plan.Steps == (crash and 14 or 11))
    local function action(row, tick, name)
        assert(row.target == plan.AnchorTick+tick and row.send == row.target-6 and row.action == name,
            "Rejoin action or target tick differs")
    end
    action(original[1],30,"take")
    for i=2,21 do action(original[i],58+i,"right") end
    if moving then
        action(original[22],150,"right")
        action(original[23],214,"release")
    elseif not crash then action(original[22],240,"left") end
    action(replacement[1],220,"take")
    action(replacement[2],240,"right")
end

-- Ask the live collection's own exit check. The fixture supplies one closed
-- exit and the +150 Host commit on a shared clock, and never compares them.
local function crash_exit_accepted(s, old, exit_tick)
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local lifetime = import("lifetime",{rootdir=os.scriptdir(),anonymous=true})
    local hz, per_tick, pin = 10000000, 1000, string.rep("A",64)
    local commit = {kind="laneCommit",tick=s.AnchorTick+150,sequence=82,snapshotStatus="observed",
        preApplyQpc=(s.AnchorTick+150)*per_tick,preApplyQpcHz=hz}
    local function supervised(fields)
        fields.pid, fields.capture, fields.birthId, fields.exitTime = old.pid, "capture.jsonl", "301", "302"
        fields.startedAt, fields.exitedAt = "2026-12-29T20:00:00.0000000Z", "2026-12-29T20:00:02.0000000Z"
        fields.exitObservedQpc, fields.exitQpcHz = exit_tick*per_tick, hz
        return fields
    end
    local exit = supervised({schema=1,code=old.exit})
    local closed = supervised({identity=old.identity,role=old.role,attempt=old.attempt,exit=old.exit,code=old.exit,
        exitSha256=pin,closed=true,stop="Crash",cleanup_failed=false,substep="complete"})
    local observer = {ProofId=s.ProofId,RunId=s.RunId,HostProcess=s.HostProcess,SessionId=122,
        Rows={{Kind="OriginalExited",Order=1,HasExited=old.exited,Process=old.identity,Role=old.role,Attempt=old.attempt,
            Pid=old.pid,EvidenceId=pin,exitObservedQpc=exit.exitObservedQpc,exitQpcHz=hz}}}
    local collection = {ProofId=s.ProofId,RunId=s.RunId,HostProcess=s.HostProcess,AnchorTick=s.AnchorTick}
    local host = {header={kind="authorityCapture",schemaVersion=1,process=s.HostProcess,runId=122,sessionId=122},
        commits={[commit.tick]=commit},rows={[commit.sequence]=commit}}
    local ok, result = pcall(lifetime.held_exit,observer,closed,collection,exit,host,pin)
    if ok then
        assert(result.Exit == exit.exitObservedQpc and result.BeforeApply == commit.preApplyQpc)
        return true
    end
    -- Any other refusal is a broken fixture, not the cutoff under test.
    assert(tostring(result):find("original B exit not independently ordered before +150",1,true),tostring(result))
    return false
end

local function replay(s, plan, expected, crash, change, null)
    check_inputs(plan,crash)
    local active, observed, clock = {}, {}, 0
    local times, order = s.Timing, s.Lifecycle
    local function stamp(key)
        clock = clock + 1
        if key then assert(not times[key]); times[key] = clock end
        return clock
    end
    local function event(kind, role, signal, instance)
        local p = instance or active[role]
        assert(p, "Event without active role " .. role)
        table.insert(s.Events,{Order=#s.Events+1, Kind=kind, Role=role, Process=p.identity,
            Attempt=p.attempt, Signal=signal, At=stamp()})
        return #s.Events
    end
    local function phase(role, signal, tick)
        local p = active[role]
        assert(p and not p.exited and positive(tick))
        table.insert(s.Phases,{signal=signal, process=p.identity, attempt=p.attempt, role=p.role, epoch=p.epoch,
            log=p.role..".log", line=#s.Phases+1, tick=tick})
    end
    local function start(role, id, name, attempt)
        assert(not active[role])
        local process = {identity=id, role=name, attempt=attempt, pid=500+id, exited=false}
        for _,p in ipairs(s.Processes) do assert(p.identity ~= id) end
        table.insert(s.Processes,process)
        active[role] = process
        return event("Started",role)
    end
    local function stop(role, mode)
        local p = active[role]
        assert(p and (mode == "ObservedExit") == p.exited)
        p.exited, p.exit = true, mode == "Crash" and 1 or 0
        local index = event("Exited",role)
        s.Events[index].ExitKind = mode
        if role == "BOriginal" then
            assert(not order.OriginalExitOrder)
            order.OriginalExitOrder, order.OriginalExitKind = index, mode
        end
        active[role] = nil
    end
    local function mark(signal) table.insert(observed,signal) end
    local old, new, held, cutoff, host_tick = nil, nil, nil, nil, 500
    local barrier = crash and "observed-crash-exit" or "observed-original-still-live"
    local replacement = crash and "replacement-retired-old-peer-before-timeout" or "overlap-retired-old-generation"
    local final = crash and "replacement-moves-once" or "single-generation-effect"
    for _,step in ipairs(plan.Steps) do
        local role, signal = step.Role, step.Signal
        if step.Action == "Start" then
            if role == "Host" then
                assert(#s.Events == 0)
                start(role,22,"Host",1)
            elseif role == "A" then
                assert(crash and step.Player == "A" and step.Attempt == 1 and #s.Events == 2
                    and s.Events[2].Signal == "host-ready")
                start(role,30,"A",1)
            elseif role == "BOriginal" then
                assert(not crash or (active.A and active.A.epoch == 700))
                assert(active.Host and host_tick < plan.AnchorTick and step.Player == "B" and step.Attempt == 1)
                order.OriginalStartOrder = start(role,31,"B",1)
                old = active[role]
                order.OriginalProcess = old.identity
            else
                assert(role == "BReplacement" and step.Player == "B" and step.Attempt == 2 and held
                    and step.After == barrier and old.exited == crash)
                if crash then
                    assert(order.OriginalExitKind == "Crash" and old.exit == 1)
                    observe(s.Rows,"OriginalExited",stamp(),{Process=old.identity,HasExited=old.exited})
                else assert(active.BOriginal == old) end
                stamp("barrier")
                event("Barrier","BOriginal",barrier,old)
                mark(barrier)
                if crash then observe(s.Rows,"ReplacementStarting",stamp(),{Process=old.identity}) end
                stamp("startEntered")
                order.ReplacementStartOrder = start(role,32,"BClean",2)
                new = active[role]
                order.ReplacementProcess = new.identity
                stamp("startReturned")
            end
        elseif step.Action == "Wait" then
            if signal == "host-ready" then
                assert(role == "Host")
                phase(role,signal,host_tick)
            elseif signal == "variant-a-first-baseline" then
                assert(crash and role == "A" and active.A and not active.A.epoch
                    and step.ByTick == plan.AnchorTick+93)
                active.A.epoch, host_tick = 700, host_tick+1
                assert(host_tick <= step.ByTick)
                phase(role,signal,host_tick)
            elseif signal == "original-holds-after-entry" then
                assert(role == "BOriginal" and step.Tick == 694)
                old.epoch, held, host_tick = 701, step.Tick, step.Tick
                phase(role,"variant-original-first-baseline",held-2)
                phase(role,signal,held)
                stamp("hold")
                mark(signal)
            elseif signal == replacement then
                assert(role == "Host" and active.BReplacement == new and step.ByTick > held)
                cutoff = step.ByTick
                if change.missing then
                    host_tick = cutoff+1
                    if host_tick > cutoff then
                        stamp("cutoffObserved")
                        times.cutoffHostTick = host_tick
                        return "missed the host tick deadline"
                    end
                end
                local presentation = frame()
                if change.process then presentation.Process = change.process end
                if change.late then old.exited = true end
                if presentation.Process ~= new.identity or presentation.Attempt ~= new.attempt then
                    return "does not match the replacement process"
                end
                observe(s.Rows,"FrameJoined",stamp(),presentation)
                if not crash then
                    if old.exited then return "lacked observed overlap" end
                    observe(s.Rows,"OriginalLive",stamp(),{Process=old.identity,HasExited=old.exited})
                end
                order.ReplacementAttemptOrder = event("Presented","BReplacement",presentation.EvidenceId)
                stamp("presented")
                mark("replacement-attempt")
                -- In this variant the first observation has a frame but no authority yet.
                if change.exitAfter then
                    assert(not crash and not old.exited and s.NativeStatus == "unavailable" and not s.HostReplacement)
                    old.exited = true
                    stamp("exitAfterPresentation")
                    assert(frame().EvidenceId == presentation.EvidenceId)
                end
                local prefix = journal(null,change.atExpiry,false)
                local verdict, claim = authority(prefix,null,held,cutoff,presentation,false)
                if verdict ~= "pass" then return verdict end
                s.HostReplacement, s.Claim, s.NativeStatus = prefix, claim, "provisional"
                stamp("authorityMatched")
                mark("old-peer-retired-by-replacement")
                mark("replacement-active")
            elseif signal == "replacement-first-baseline" then
                assert(role == "BReplacement" and s.NativeStatus == "provisional" and step.ByTick == cutoff)
                new.epoch = frame().Epoch
                local admitted = s.HostReplacement[4]
                assert(new.epoch == admitted.epoch and frame().BaselineTick == cutoff-1 and admitted.tick <= cutoff-1)
                phase(role,signal,cutoff-1)
                stamp("baselineMatched")
                mark(signal)
            elseif signal == final then
                assert(role == (crash and "BReplacement" or "Host") and step.Tick == 854 and times.baselineMatched)
                phase(role,signal,step.Tick)
                if not crash then phase("BReplacement","variant-replacement-final-recipient",step.Tick) end
                mark(signal)
            else raise("Unknown variant signal %s",signal) end
            event("Barrier",role,signal)
        elseif step.Action == "Stop" then
            if step.Mode == "Crash" then
                assert(crash and role == "BOriginal" and step.BeforeTick == s.AnchorTick+150
                    and host_tick < step.BeforeTick)
                times.stopEnteredHostTick = host_tick
                stamp("stopEntered")
                stop(role,"Crash")
                stamp("stopReturned")
                -- Independent fixture sample after exit, not the +94 hold reused.
                host_tick = s.AnchorTick + (change.postStopOffset or 149)
                times.stopReturnedHostTick = host_tick
                assert(host_tick >= times.stopEnteredHostTick)
                if not crash_exit_accepted(s,old,host_tick) then return "original exit missed exclusive crash cutoff" end
            elseif step.Mode == "CleanIfRunning" then
                assert(not crash and role == "BOriginal" and s.HostReplacement)
                event("Barrier",role,"original-stop-state")
                stop(role,old.exited and "ObservedExit" or "Clean")
            else
                assert(step.Mode == "Clean" and (role == "BReplacement" or
                    (role == "A" and crash and new and new.exited and new.exit == 0 and observed[#observed] == final) or
                    (role == "Host" and not active.A and not active.BOriginal and not active.BReplacement)))
                stop(role,"Clean")
            end
        else raise("Unexpected rejoin step") end
    end
    assert(same(observed,expected) and #s.Processes == (crash and 4 or 3) and s.Events[#s.Events].Role == "Host"
        and s.Events[#s.Events].Kind == "Exited" and s.NativeStatus == "provisional")
    for _,p in ipairs(s.Processes) do assert(p.exited and p.exit ~= nil) end
    assert(order.OriginalStartOrder < order.ReplacementStartOrder and order.ReplacementStartOrder < order.ReplacementAttemptOrder)
    if crash then
        assert(order.OriginalExitKind == "Crash" and order.OriginalExitOrder < order.ReplacementStartOrder)
    else
        assert(not times.stopEntered and order.OriginalExitKind == (change.exitAfter and "ObservedExit" or "Clean")
            and order.ReplacementAttemptOrder < order.OriginalExitOrder
            and s.Phases[#s.Phases].signal == "variant-replacement-final-recipient")
    end
    local previous = times.hold
    if crash then
        assert(previous < times.stopEntered and times.stopEntered < times.stopReturned)
        previous = times.stopReturned
    end
    for _,key in ipairs({"barrier","startEntered","startReturned","presented","authorityMatched","baselineMatched"}) do
        assert(positive(times[key]) and times[key] > previous, "Missing or reversed timing " .. key)
        previous = times[key]
    end
    return "pass", held, cutoff
end

local function lifecycle(data, spec, plan, registry, work, crash, null)
    local change = {}
    if spec.change[1] then
        local key, value = spec.change[1], spec.change[2]
        assert((key == "registry" and value == "wrong") or (key == "process" and positive(value))
            or (crash and key == "postStopOffset" and (value == 150 or value == 151))
            or (value == true and (key == "exitAfter" or key == "atExpiry" or key == "late" or key == "missing")),
            "Unknown lifecycle change")
        assert((spec.expect == "pass") == (key == "exitAfter"), "Unexpected lifecycle control")
        change[key] = value
    end
    local pin = change.registry and string.rep("f",64) or spec.registry
    if hash.sha256(registry):lower() ~= pin then return "registry differs" end
    local s = {kind="offline-fixture", RunId=spec.id, ProofId=spec.proof, SchemaVersion=1, HostProcess=22,
        RegistrySha256=pin, AnchorTick=600, NativeStatus="unavailable", Events=data.array(), Processes=data.array(),
        Phases=data.array(), Rows=data.array(), Lifecycle={}, Timing={}}
    local material = path.join(work,"materialized-plan.json")
    data.write(material,materialize(plan,s.ProofId,s.AnchorTick))
    s.MaterializedPlanSha256 = hash.sha256(material)
    local result, held, cutoff = replay(s,data.read(material),plan.order,crash,change,null)
    s.CollectionComplete = result == "pass"
    if change.postStopOffset then
        local t = s.Timing
        assert(t.stopEnteredHostTick == s.AnchorTick+94 and t.stopReturnedHostTick == s.AnchorTick+change.postStopOffset
            and t.stopReturned > t.stopEntered and s.Lifecycle.OriginalExitKind == "Crash"
            and not t.barrier and not t.startEntered and not s.Lifecycle.ReplacementProcess and not s.HostReplacement,
            "Late original exit received replacement credit")
    end
    if spec.id=="immediate-after-crash" then clock_controls(null,held,cutoff) end
    if change.missing then
        local t = s.Timing
        assert(t.startReturned and t.cutoffHostTick == 811 and not t.presented and not t.authorityMatched
            and not t.baselineMatched and not s.HostReplacement, "Missing producer received replacement credit")
    end
    local observer = path.join(work,"rejoin-observer.json")
    if s.CollectionComplete then
        local terminal = path.join(work,"closed-authority.json")
        data.write(terminal,journal(null,change.atExpiry,true))
        local closed = data.read(terminal)
        local verdict, claim = authority(closed,null,held,cutoff,frame(),true)
        local original, replacement = s.Processes[crash and 3 or 2], s.Processes[crash and 4 or 3]
        assert(verdict == "pass" and same(s.Claim,claim) and closed[2].epoch == original.epoch
            and closed[4].epoch == replacement.epoch and s.NativeStatus == "provisional")
        for n,row in ipairs(s.HostReplacement) do assert(same(row,closed[n]), "Changed completed authority") end
        s.NativeExpiry, s.NativeStatus = {Claim=claim, JournalSha256=hash.sha256(terminal),
            Binding={OldPeer=501,NewPeer=502,OldEpoch=701,NewEpoch=702,Player=40,
                ClockInstance=4,ClockEpoch=5}}, "before"
        data.write(observer,{kind="offline-fixture", SchemaVersion=1, ProofId=s.ProofId, RunId=s.RunId, SessionId=122,
            HostProcess=22, Original=original, Replacement=replacement, Rows=s.Rows})
        s.ObserverSha256 = hash.sha256(observer)
        assert(observer_result(data.read(observer).Rows,frame(),crash) == "pass", "Invalid lifecycle observer")
    end
    assert(hash.sha256(material) == s.MaterializedPlanSha256)
    local collection = path.join(work,"rejoin-collection.json")
    data.write(collection,s)
    local saved = data.read(collection)
    assert(saved.ProofId == spec.proof and saved.RunId == spec.id and saved.CollectionComplete == (result == "pass"))
    if saved.CollectionComplete then
        assert(saved.NativeStatus == "before" and saved.ObserverSha256 == hash.sha256(observer))
        local terminal = path.join(work,"closed-authority.json")
        local closed = data.read(terminal)
        assert(hash.sha256(terminal)==saved.NativeExpiry.JournalSha256 and same(saved.HostReplacement[2],closed[2])
            and same(saved.HostReplacement[3],closed[3]) and same(saved.HostReplacement[4],closed[4]))
        local options={rootdir=os.scriptdir(),anonymous=true}
        local live=import("review_motion",options)
        assert(live.verify_native(saved.NativeExpiry,closed[2],closed[3],closed[4],import("sources",options)))
    else assert(saved.NativeStatus ~= "before" and not saved.NativeExpiry) end
    return result
end

local function closed_control(spec,data)
    local options = {rootdir=os.scriptdir(),anonymous=true}
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local key, value = spec.change[1], spec.change[2]
    local inspect, mutate, reason
    if key == "cleanExit" then
        assert(value == 1)
        local life = import("lifetime",options)
        local process = {role="BClean",stop="Clean",exit=0,exitedAt="2026-12-29T00:00:01.0000000Z"}
        local row = {EvidenceId="process-exit",ExitCode=0,ExitedAt=process.exitedAt,ExitKind="Clean"}
        inspect = function() life.verify_exit(row,process,"Clean") end
        mutate = function() row.ExitCode, process.exit = value, value end
        reason = "Exit and launcher disagree"
    else
        assert((key == "peer" and value == 502) or (key == "player" and value == 41))
        local src = import("sources",options)
        local json = import("core.base.json",{anonymous=true})
        local rows = journal(data.decode("null"),false,true)
        inspect = function()
            local lines = {}
            for i,r in ipairs(rows) do lines[i] = json.encode(r,{pure=true}) end
            local parsed = src.journal(table.concat(lines,"\n").."\n",data,122,22,true)
            assert(parsed.retired[701].sequence == 2)
        end
        mutate = function() rows[3][key] = value end
        reason = "unmatched retirement"
    end
    inspect()
    mutate()
    local ok,err = pcall(inspect)
    assert(not ok and tostring(err):find(reason,1,true),"missing closed rejoin refusal for "..key)
    return reason
end

function check(ctx, row, spec, work)
    local data = import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    local registry = path.join(ctx.root,"tools/pipeline/domains/gameplay/session/rejoin-plans.json")
    assert(hash.sha256(registry):lower() == spec.registry, "Rejoin registry changed")
    local plan = data.read(registry).Variants[spec.proof]
    local crash = spec.proof == "crash-rejoin-inside-timeout" or spec.proof == "crash-rejoin-moving-owner"
    assert(plan and (crash or spec.proof == "concurrent-same-player") and data.is_array(spec.change)
        and (#spec.change == 0 or #spec.change == 2), "Invalid rejoin fixture")
    local result, rows
    if spec.phase == "closed" then
        assert(spec.proof == "crash-rejoin-inside-timeout" and #spec.change == 2)
        result = closed_control(spec,data)
    elseif spec.phase == "observer" then
        assert((spec.expect == "pass") == (#spec.change == 0), "Unexpected observer control")
        result, rows = observer_case(crash,spec.change,data.decode("null"))
    else
        assert(spec.phase == "lifecycle", "Unknown variant case kind")
        result = lifecycle(data,spec,plan,registry,work,crash,data.decode("null"))
    end
    assert(result == spec.expect, "Unexpected variant outcome: " .. result)
    assert(hash.sha256(registry):lower() == spec.registry, "Rejoin registry changed during replay")
    data.write(path.join(work,"variant.json"),{kind="offline-fixture",id=row.id,proof=spec.proof,result=result,rows=rows})
    return true
end
