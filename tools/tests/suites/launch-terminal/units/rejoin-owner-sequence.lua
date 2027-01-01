-- The lane belongs to the original until retirement, then to nobody until the
-- replacement takes it at +220. Both generations share player 71.
local ANCHOR = 4000
local RETIRED, ADMITTED, BASELINE = ANCHOR + 180, ANCHOR + 190, ANCHOR + 200
local TAKE, MOVE, FINAL = ANCHOR + 220, ANCHOR + 240, ANCHOR + 254

local function scheduled_owner(tick)
    if tick < RETIRED or tick >= TAKE then return "71" end
    return "null"
end

local function host_journal(change)
    local rows, count = {
        '{"kind":"authorityCapture","schemaVersion":1,"runId":9,"sessionId":9,"process":100}'
    }, 0
    local function record(body)
        count = count + 1
        rows[#rows + 1] = '{"sequence":' .. count .. "," .. body .. "}"
        return count
    end
    local function collect(tick, action, input)
        return record(string.format('"kind":"host_input_collected","peer":11,"epoch":2,"player":71,"inputSequence":%d,'
            .. '"targetTick":%d,"collectedTick":%d,"collectOrdinal":%d,"action":"%s"', input, tick, tick, input, action))
    end
    local function applied(tick, action, input, collected, commit, epoch, result)
        record(string.format('"kind":"appliedLaneInput","peer":11,"epoch":%d,"player":71,"inputSequence":%d,'
            .. '"targetTick":%d,"action":"%s","collectOrdinal":%d,"collectedRef":%d,"commitRef":%d,"tick":%d,"bodyId":5,%s',
            epoch, input, tick, action, input, collected, commit, tick, result))
    end
    record('"kind":"admittedPeer","peer":10,"epoch":1,"player":71,"tick":3990')
    for tick = ANCHOR + 94, FINAL do
        if tick == RETIRED then
            record('"kind":"retiredPeer","peer":10,"epoch":1,"player":71,"reason":"replacement","tick":' .. tick)
        elseif tick == ADMITTED then
            record('"kind":"admittedPeer","peer":11,"epoch":2,"player":71,"tick":' .. tick)
        end
        local collected
        if tick == TAKE then collected = collect(tick, "take", 1)
        elseif tick == MOVE then collected = collect(tick, "right", 2) end
        local before, after = tick > MOVE and 110 or 100, tick >= MOVE and 110 or 100
        local revision = tick < RETIRED and 3 or tick < TAKE and 4 or tick < MOVE and 5 or 6
        local commit = record(string.format('"kind":"laneCommit","tick":%d,"requestId":%s,"committedDirection":%s,'
            .. '"beforeXMm":%d,"afterXMm":%d,"snapshotStatus":"observed","snapshot":{"bodyId":5,"owner":%s,'
            .. '"revision":%d,"contacts":1,"positionMm":[%d,0,0]}', tick, tick == MOVE and "33" or "null",
            tick == MOVE and "1" or "null", before, after,
            change.owner and change.owner[tick] or scheduled_owner(tick), revision, after))
        if tick == TAKE and change.take ~= "missing" then
            local result = '"beforeOwner":' .. (change.take == "held" and "71" or "null")
                .. ',"afterOwner":71,"beforeRevision":4,"afterRevision":5'
            applied(tick, "take", 1, collected, commit, change.take == "retired generation" and 1 or 2, result)
            if change.take == "duplicate" then applied(tick, "take", 1, collected, commit, 2, result) end
        elseif tick == MOVE then
            applied(tick, "right", 2, collected, commit, 2, '"requestId":33,"beforeXMm":100,"afterXMm":110')
        end
    end
    return table.concat(rows, "\n") .. "\n"
end

local function client_line(epoch, tick, change)
    local owner = change.client_owner and change.client_owner[tick]
        or change.owner and change.owner[tick] or scheduled_owner(tick)
    return string.format("client_observation local_us=5 epoch=%d tick=%d body_id=5 position_mm=[%d,0,0]"
        .. " owner=%s revision=%d contacts=1 baseline=%s\n", epoch, tick, tick >= MOVE and 110 or 100,
        owner == "null" and "None" or "Some(" .. owner .. ")", tick < RETIRED and 3 or tick < TAKE and 4 or 6,
        tick == BASELINE and "true" or "false")
end

function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local core = import("tools.pipeline.core.data", opts)
    local observations = import("tools.pipeline.domains.daybreak.observations", opts)
    local rejoin = import("tools.pipeline.domains.daybreak.rejoin", opts)
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local plan = {Variant="concurrent-same-player", AnchorTick=ANCHOR, Expected={OriginalXmm=100, OriginalHits=1,
        BaselineXmm=100, BaselineHits=1, MoveXmm=110, NewCueCount=0}}
    local count = 0

    local function fixture(change, exercise)
        count = count + 1
        local function publish(name, raw)
            local file = path.join(work, count .. "-" .. name)
            io.writefile(file, raw, {encoding="binary"})
            return file
        end
        local function client(role, attempt, identity, epoch, ticks)
            local lines = {}
            for _, tick in ipairs(ticks) do lines[#lines + 1] = client_line(epoch, tick, change) end
            return {role=role, attempt=attempt, identity=identity, run=9, session=9, baselineEpoch=tostring(epoch),
                stdout=publish(role .. ".log", table.concat(lines)),
                capture=publish(role .. ".jsonl", '{"kind":"capture","schemaVersion":1,"role":"client","runId":9,"sessionId":9,"process":'
                    .. identity .. '}\n{"kind":"fixture","sequence":1}\n{"kind":"end","droppedRecords":0,"attempted":1,"written":1}\n')}
        end
        local records = {
            Host={authority=publish("host.jsonl", host_journal(change)), run=9, session=9, identity=100},
            B=client("B", 1, 102, 1, {ANCHOR + 94}),
            BClean=client("BClean", 2, 103, 2, {BASELINE, FINAL})
        }
        local obs = observations.open(ctx, core)
        local ok, failure = pcall(function()
            assert(obs.authority(records.Host))
            local original = assert(obs.client_rows(records.B, true)[1])
            local received = obs.client_rows(records.BClean, true)
            local baseline, final = assert(received[1]), assert(received[2])
            local retired
            for _, row in pairs(obs.journal) do if row.kind == "retiredPeer" then retired = row end end
            local native = {original=assert(obs.admissions["1"]), retired=assert(retired),
                admitted=assert(obs.admissions["2"]), originalRef=assert(obs.admissions["2"]).originalRef}
            local phases = {["original-holds-after-entry"]=original, ["replacement-first-baseline"]=baseline,
                ["variant-replacement-final-recipient"]=final, ["overlap-retired-old-generation"]=native,
                ["replacement-attempt"]={baseline=baseline}}
            exercise(function() return rejoin.effect(plan, records.BClean, original, native, final, obs) end,
                function() return rejoin.verify(plan, records, phases, obs) end)
        end)
        assert(obs.close(), "fixture reader did not close")
        assert(ok, failure)
    end
    local function refuses(callback, reason)
        local ok, failure = pcall(callback)
        assert(not ok and tostring(failure):find(reason, 1, true), "wrong refusal: " .. tostring(failure))
    end

    fixture({}, function(effect, verify)
        assert(effect() == 1, "correct owner sequence lost its displacement")
        local result = verify()
        assert(result.status == "original-rejoin-sources-retained" and result.appliedDisplacements == 1,
            "correct owner sequence was refused")
    end)

    -- Host commits between the client samples, including every boundary tick.
    local wrong = {
        {ANCHOR + 100, "null"}, {ANCHOR + 100, "72"}, {RETIRED - 1, "null"},
        {RETIRED, "71"}, {ADMITTED, "71"}, {TAKE - 1, "71"}, {TAKE - 1, "72"},
        {TAKE, "null"}, {TAKE + 1, "72"}, {MOVE, "null"}
    }
    for _, row in ipairs(wrong) do
        fixture({owner={[row[1]]=row[2]}}, function(effect, verify)
            local reason = string.format("original rejoin owner sequence differs at %d", row[1])
            refuses(effect, reason)
            refuses(verify, reason)
        end)
    end
    -- Host and recipient agree on the same wrong owner at each sampled step.
    for _, row in ipairs({{ANCHOR + 94, "null"}, {ANCHOR + 94, "72"}, {BASELINE, "71"}, {FINAL, "null"}, {FINAL, "72"}}) do
        fixture({owner={[row[1]]=row[2]}}, function(effect, verify)
            refuses(effect, string.format("original rejoin owner sequence differs at %d", row[1]))
            refuses(verify, "original rejoin owner sequence differs")
        end)
    end
    -- A correct recipient cannot hide a Host that still shows the old owner.
    fixture({owner={[BASELINE]="71"}, client_owner={[BASELINE]="null"}}, function(_, verify)
        refuses(verify, "original rejoin Host/recipient snapshot differs")
    end)
    local take = "original rejoin ownership is not the exact replacement take"
    for kind, reason in pairs({
        missing="original replacement take observation missing",
        duplicate="ambiguous original lifecycle occurrence",
        ["retired generation"]=take,
        held=take
    }) do
        fixture({take=kind}, function(effect, verify)
            refuses(effect, reason)
            refuses(verify, reason)
        end)
    end
    return {sequenceAccepted=true, wrongCommitsRefused=#wrong, wrongSamplesRefused=5, wrongTakesRefused=4}
end
