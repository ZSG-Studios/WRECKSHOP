-- Offline, process-bound samples and Host journals. Never claim a live run.
local function integer(v)
    return type(v) == "number" and v % 1 == 0
end

local function positive(v)
    return integer(v) and v > 0
end

local function copy(row)
    local out = {}
    for k,v in pairs(row) do out[k] = v end
    return out
end

local checkpoints = {
    {"a-baseline", 20, -100, 0, 0}, {"a-entry", 84, 10, 1, 12},
    {"a-held-inside", 144, 10, 1, 12}, {"a-exit", 184, 100, 1, 21},
    {"b-first-join", 300, 100, 1, 21}
}

local function early_fixture(mode, change, null)
    local a = {role="A", identity=102, attempt=1, log="early-a.log", epoch=11}
    local b = {role="B", identity=103, attempt=mode == "Protocol" and 2 or 1, log="early-b.log", epoch=21}
    local logs, phases = {[a.log]={}, [b.log]={}}, {}
    local host = {{kind="authorityCapture", schemaVersion=1, runId=77, sessionId=77, process=101},
                  {kind="admittedPeer", sequence=1, epoch=11, peer=401, player=301}}
    for n, row in ipairs(checkpoints) do
        local client = n == 5 and b or a
        if client == b then
            table.insert(host, {kind="admittedPeer", sequence=#host, epoch=21, peer=402, player=302})
        end
        local log = logs[client.log]
        local id, tick, x, hits, rev = row[1], row[2], row[3], row[4], row[5]
        table.insert(log, string.format("client_observation local_us=%d epoch=%d tick=%d body_id=9 " ..
            "position_mm=[%d, 0, 0] owner=%s revision=%d contacts=%d baseline=%s",
            tick, client.epoch, tick, x, n == 1 and "None" or "Some(301)", rev, hits, tostring(#log == 0)))
        table.insert(phases, {signal=id, role=client.role, process=client.identity, attempt=client.attempt,
            log=client.log, line=#log, epoch=client.epoch, tick=tick})
        local snapshot = {bodyId=9, positionMm={x,0,0}, owner=n == 1 and null or 301,
                          revision=rev, contacts=hits}
        if change[1] == "entry" and tick == 84 then snapshot.positionMm[1] = change[2] end
        if change[1] == "contacts" and tick == 144 then snapshot.contacts = change[2] end
        table.insert(host, {kind="laneCommit", sequence=#host, tick=tick, snapshotStatus="observed", snapshot=snapshot})
        if n == 1 then
            table.insert(host, {kind="laneCommit", sequence=#host, tick=60, requestId=9,
                                beforeXMm=-100, afterXMm=-90, snapshotStatus="observed"})
        end
    end
    table.insert(host, {kind="end", complete=true, lastTick=300, attempted=8, written=8,
                        droppedRecords=0, incompleteTicks=0, workerTelemetryDrops=0})
    return {children={a,b}, phases=phases, logs=logs, authority=host}
end

local function read_sample(context, n, null)
    local phase, expected = context.phases[n], checkpoints[n]
    local child = context.children[n == 5 and 2 or 1]
    assert(phase.signal == expected[1] and phase.process == child.identity and phase.role == child.role
        and phase.attempt == child.attempt and phase.log == child.log and positive(phase.line)
        and phase.epoch == child.epoch, "Movement phase process binding differs")
    local line = context.logs[phase.log][phase.line]
    local epoch, tick, body, x, y, z, owner, rev, hits, baseline = line:match(
        "^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+) " ..
        "position_mm=%[(%-?%d+), (%-?%d+), (%-?%d+)%] owner=(%S+) revision=(%d+) contacts=(%d+) baseline=(%a+)$")
    assert(tonumber(epoch) == child.epoch and tonumber(tick) == phase.tick and phase.tick == expected[2]
        and tonumber(x) == expected[3] and tonumber(hits) == expected[4]
        and baseline == tostring(n == 1 or n == 5), "Movement observation differs at " .. phase.signal)
    if owner == "None" then
        owner = null
    else
        owner = tonumber(owner:match("^Some%((%d+)%)$"))
        assert(positive(owner), "Malformed observation owner")
    end
    return {tick=phase.tick, process=phase.process, line=phase.line, bodyId=tonumber(body), owner=owner,
            positionMm={tonumber(x),tonumber(y),tonumber(z)}, contacts=tonumber(hits), revision=tonumber(rev)}
end

local function early(context, null)
    local host = context.authority
    local header, footer = host[1], host[#host]
    assert(header.kind == "authorityCapture" and header.schemaVersion == 1 and header.process == 101
        and header.sessionId == 77 and header.runId == 77 and footer.kind == "end" and footer.complete == true
        and footer.lastTick == 300 and footer.attempted == #host-2 and footer.written == footer.attempted
        and footer.droppedRecords == 0 and footer.incompleteTicks == 0 and footer.workerTelemetryDrops == 0,
        "Incomplete movement authority")
    local commits, admitted, moves = {}, {}, 0
    for i = 2, #host-1 do
        local event = host[i]
        assert(event.sequence == i-1, "Authority sequence gap")
        if event.kind == "admittedPeer" then
            assert(not admitted[event.epoch] and positive(event.player) and positive(event.peer))
            admitted[event.epoch] = event
        else
            assert(event.kind == "laneCommit" and event.snapshotStatus == "observed" and not commits[event.tick])
            commits[event.tick] = event
            if positive(event.requestId) and event.tick > 20 and event.tick <= 184 and
               integer(event.beforeXMm) and integer(event.afterXMm) and event.beforeXMm ~= event.afterXMm then
                moves = moves + 1
            end
        end
    end
    local a, b = admitted[context.children[1].epoch], admitted[context.children[2].epoch]
    assert(a.peer ~= b.peer and a.player ~= b.player and #context.phases == 5 and moves > 0)
    local samples = {}
    for n = 1,5 do samples[n] = read_sample(context, n, null) end
    local before, entry, held, moved, joined = samples[1], samples[2], samples[3], samples[4], samples[5]
    assert(before.tick < entry.tick and entry.tick < held.tick and held.tick < moved.tick and moved.tick <= joined.tick
        and before.process == moved.process and entry.process == before.process and held.process == before.process
        and joined.process ~= moved.process and before.owner == null and moved.owner == a.player
        and entry.owner == moved.owner and held.owner == moved.owner and joined.owner == moved.owner
        and moved.revision > before.revision and before.positionMm[1] ~= moved.positionMm[1],
        "Movement and first baseline do not describe one controlled body")
    for n, sample in ipairs(samples) do
        local commit = commits[sample.tick]
        local snap = commit and commit.snapshot
        assert(sample.bodyId == before.bodyId and commit.sequence > (n == 5 and b or a).sequence)
        if not snap or snap.bodyId ~= sample.bodyId or snap.owner ~= sample.owner or snap.contacts ~= sample.contacts
            or snap.revision ~= sample.revision or #snap.positionMm ~= 3
            or table.concat(snap.positionMm, "|") ~= table.concat(sample.positionMm, "|") then
            return "host and recipient disagree at tick " .. tostring(sample.tick)
        end
        sample.hostSequence = commit.sequence
    end
    assert(entry.hostSequence == 4 and held.hostSequence == 5 and moves == 1)
    return "pass", {samples=samples, observedDisplacements=moves}
end

local function return_fixture(change, null)
    local retired = {peer=402, epoch=21, player=302, tick=1862, sequence=15, reason="unknown"}
    local take = {peer=401, epoch=11, player=301, sequence=17, tick=2020, targetTick=2020,
        action="take", beforeOwner=null, afterOwner=301, bodyId=9, inputSequence=31}
    local move = {peer=401, epoch=11, player=301, sequence=19, tick=2040, targetTick=2040,
        action="right", beforeXMm=110, afterXMm=120, bodyId=9, inputSequence=32, requestId=83}
    local stop = {verdict="client-local-disconnect", epoch=21, requestedTick=1860}
    local retirements, effects = {retired}, {take,move}
    local key, v = change[1], change[2]
    if key == "retired" then retired.tick, retired.sequence = v, 18
    elseif key == "body" then move.bodyId = v
    elseif key == "beforeOwner" then take.beforeOwner = v
    elseif key == "retirements" then assert(v == 0); table.remove(retirements)
    elseif key == "duplicate" then
        local duplicate = copy(move)
        duplicate.tick, duplicate.targetTick = v, v
        table.insert(effects, duplicate)
    elseif key == "extra" or key == "confirmation" then
        local extra = copy(move)
        extra.tick, extra.targetTick, extra.sequence, extra.requestId, extra.inputSequence = v, v, 14, 82, 30
        if key == "confirmation" then
            stop.requestedTick = v
            extra.peer, extra.epoch, extra.player = 402, 21, 302
            extra.tick, extra.targetTick, extra.sequence = 1840, 1840, 12
        end
        table.insert(effects, 1, extra)
    else assert(key == nil, "Unknown first-return mutation") end
    return {stop=stop, retirements=retirements, effects=effects, fresh=1854, away=2054,
        entry={peer=402,epoch=21,player=302,sequence=10}, nextEntry={peer=403,epoch=22,player=302,sequence=25},
        actor={peer=401,epoch=11,player=301,sequence=1}}
end

local function first_return(f, null)
    local stop, entry, actor, next_entry = f.stop, f.entry, f.actor, f.nextEntry
    local retired, actions = {}, {}
    for _,event in ipairs(f.retirements) do
        if event.epoch == entry.epoch then table.insert(retired,event) end
    end
    -- A client can trail its Host. Inspect the entire Host checkpoint interval.
    for _,event in ipairs(f.effects) do
        if event.tick > f.fresh and event.tick <= f.away then table.insert(actions,event) end
    end
    if stop.verdict ~= "client-local-disconnect" or stop.epoch ~= entry.epoch or not positive(stop.requestedTick)
        or #retired ~= 1 or #actions ~= 2 then return "First return lacks the local leave" end
    local r, take, move = retired[1], actions[1], actions[2]
    for _,event in ipairs({r,take,move}) do
        for _,key in ipairs({"tick","sequence","peer","epoch","player"}) do assert(positive(event[key])) end
    end
    for _,event in ipairs(actions) do
        assert(positive(event.targetTick) and positive(event.bodyId) and positive(event.inputSequence))
    end
    if take.beforeOwner ~= null or take.bodyId ~= move.bodyId or take.inputSequence >= move.inputSequence
        or not positive(move.requestId) or not integer(move.beforeXMm) or not integer(move.afterXMm) then
        return "First return lacks released control"
    end
    if r.peer ~= entry.peer or r.player ~= entry.player or (r.reason ~= "unknown" and r.reason ~= "clean")
        or r.tick < f.fresh or r.tick < stop.requestedTick or r.tick > take.tick
        or r.sequence <= entry.sequence or r.sequence >= take.sequence or take.tick <= stop.requestedTick
        or take.action ~= "take" or take.afterOwner ~= actor.player or take.tick >= move.tick
        or take.sequence >= move.sequence or move.action ~= "right" or move.afterXMm - move.beforeXMm ~= 10
        or move.sequence >= next_entry.sequence or next_entry.player ~= entry.player or next_entry.peer == entry.peer then
        return "First return lacks ordered B retirement"
    end
    for _,event in ipairs(actions) do
        assert(event.peer == actor.peer and event.epoch == actor.epoch and event.player == actor.player
            and event.targetTick == event.tick, "First return action does not match original A")
    end
    assert(r.sequence == 15 and take.sequence == 17 and move.sequence == 19)
    return "pass", {retirement=r.sequence, reason=r.reason, take=take.sequence, move=move.sequence}
end

local boundaries = {
    {"negative-limit",1701,-1,-8990,-9000}, {"negative-outward",1710,-1,-9000,-9000},
    {"negative-recovery",1720,1,-9000,-8990}, {"positive-limit",3538,1,8990,9000},
    {"positive-outward",3548,1,9000,9000}, {"positive-recovery",3558,-1,9000,8990}
}

local function lane_fixture(change)
    local anchor, lead, x = 3000, 6, -100
    local take = {send=anchor+30-lead, target=anchor+30, action="take", player=301}
    local initial = {tick=anchor+20, x=x, bodyId=9, role="A", revision=0}
    assert(initial.tick < take.send and take.target < anchor+184 and not initial.owner)
    local owned = {tick=anchor+184, x=x, bodyId=initial.bodyId, role="A", owner=take.player, revision=1}
    local passive = {tick=anchor+784, x=x, bodyId=owned.bodyId, role="B", owner=owned.owner, revision=owned.revision}
    local previous, crossing = take.target
    local script = {{812,890,-1},{1710,1,-1},{1720,1,1},{1740,1799,1},{3548,1,1},{3558,1,-1}}
    local commits, requests = {}, 0
    for _,step in ipairs(script) do
        for offset = 0,step[2]-1,20 do
            local count = math.min(20, step[2]-offset)
            assert(anchor+step[1]+offset-lead > passive.tick, "Movement precedes the passive join")
            for j = 0,count-1 do
                local target = anchor+step[1]+offset+j
                assert(target > previous, "Overlapping lane inputs")
                local before = x
                previous, requests = target, requests+1
                x = math.min(9000, math.max(-9000, x + step[3]*10))
                local boundary = boundaries[#commits+1]
                if target == anchor+2638 then crossing = x end
                if boundary and target == anchor+boundary[2] then
                    table.insert(commits, {requestId=requests, tick=target, send=target-lead, committedDirection=step[3],
                        beforeXMm=before, afterXMm=x, began=false, snapshotStatus="observed", snapshot={positionMm={x,0,0}}})
                end
            end
        end
    end
    if change[1] == "direction" then commits[2].committedDirection = change[2]
    elseif change[1] == "snapshot" then commits[6].snapshot.positionMm[1] = change[2]
    else assert(change[1] == nil, "Unknown lane-limit mutation") end
    return {anchor=anchor, requests=requests, commits=commits, tickRateHz=60, crossing=crossing,
            initial=initial, take=take, owned=owned, passive=passive}
end

local function lane(f)
    assert(f.initial.role == f.owned.role and f.initial.bodyId == f.owned.bodyId and f.owned.owner == f.take.player
        and f.owned.role ~= f.passive.role and f.passive.tick >= f.owned.tick and f.owned.bodyId == f.passive.bodyId
        and f.owned.owner == f.passive.owner and f.owned.revision == f.passive.revision
        and f.passive.x == -100 and f.crossing == 0, "Lane ownership or crossing differs")
    assert(#f.commits == 6 and f.requests == 2693, "Expected six lane checkpoints")
    for index,boundary in ipairs(boundaries) do
        local c = f.commits[index]
        local pos = c.snapshot and c.snapshot.positionMm
        if not positive(c.requestId) or c.tick ~= f.anchor+boundary[2] or c.send ~= c.tick-6
            or c.committedDirection ~= boundary[3]
            or c.beforeXMm ~= boundary[4] or c.afterXMm ~= boundary[5] or c.snapshotStatus ~= "observed"
            or not pos or #pos ~= 3 or pos[1] ~= c.afterXMm or not integer(pos[2]) or not integer(pos[3])
            or (c.beforeXMm == c.afterXMm and c.began ~= false) then
            return "authority commit differs at " .. boundary[1]
        end
    end
    return "pass", f
end

function check(ctx, row, spec, work)
    local data = import("data", {rootdir=path.join(ctx.root,"tools/pipeline/core"), anonymous=true})
    if spec.mode=="executed-bytes" then
        assert(row.id=="early-movement-executed-bytes" and spec.expect=="pass")
        local unit=import("early-movement-executed-bytes",
            {rootdir=path.join(ctx.root,"tools/tests/suites/gameplay-movement/units"),anonymous=true})
        local controls=unit.check(os.scriptdir(),data)
        data.write(path.join(work,"movement.json"),{kind="offline-fixture",id=row.id,result="pass",controls=controls})
        return true
    end
    assert(data.is_array(spec.change) and (#spec.change == 0 or #spec.change == 2))
    local null = data.decode("null")
    local function evaluate(change)
        if spec.mode == "Full" then return first_return(return_fixture(change, null), null) end
        if spec.mode == "LaneLimit" then return lane(lane_fixture(change)) end
        assert(spec.mode == "EarlyMovement" or spec.mode == "Protocol", "Unknown movement mode")
        assert(change[1] == nil or change[1] == "contacts" or change[1] == "entry", "Unknown observation mutation")
        return early(early_fixture(spec.mode,change,null),null)
    end
    if #spec.change > 0 then
        assert((spec.expect == "pass") == (spec.change[1] == "confirmation"), "Unexpected movement control")
        assert(evaluate({}) == "pass", "Nominal movement fixture failed")
    end
    local result, evidence = evaluate(spec.change)
    assert(result == spec.expect, "Unexpected movement result: " .. result)
    data.write(path.join(work,"movement.json"), {kind="offline-fixture", id=row.id, mode=spec.mode,
        change=spec.change, result=result, evidence=evidence})
    return true
end
