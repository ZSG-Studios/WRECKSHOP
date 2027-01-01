-- A client can log its first baseline before the buffered Host journal reaches
-- disk. The barrier waits for that row, and still refuses a contradiction.
local ANCHOR = 4000

function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local core = import("tools.pipeline.core.data", opts)
    local observations = import("tools.pipeline.domains.daybreak.observations", opts)
    local startup = import("tools.pipeline.domains.daybreak.trial_startup", opts)
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local signals = {
        A={Kind="FirstBaseline", SourceRole="A", ByTick=ANCHOR + 20},
        B={Kind="FirstBaseline", SourceRole="B", ByTick=ANCHOR + 784},
        Owner={Kind="ObservedOwner", SourceRole="A", ByTick=ANCHOR + 784}
    }
    local function admission(sequence, peer, epoch, player, tick)
        return string.format('{"kind":"admittedPeer","sequence":%d,"peer":%d,"epoch":%d,"player":%d,"tick":%d}\n',
            sequence, peer, epoch, player, tick)
    end
    local function commit(sequence, tick)
        return string.format('{"kind":"laneCommit","sequence":%d,"tick":%d,"snapshotStatus":"observed","snapshot":{}}\n',
            sequence, tick)
    end
    local function observed(epoch, tick, owner, baseline, x, contacts)
        return string.format("client_observation local_us=5 epoch=%d tick=%d body_id=1 position_mm=[%d,0,0]"
            .. " owner=%s revision=0 contacts=%d baseline=%s\n", epoch, tick, x or -100, owner, contacts or 0,
            baseline and "true" or "false")
    end

    local count = 0
    local function fixture(role, client, host, exercise)
        count = count + 1
        local function publish(name, raw)
            local file = path.join(work, count .. "-" .. name)
            io.writefile(file, raw, {encoding="binary"})
            return file
        end
        local authority = publish("host.jsonl",
            '{"kind":"authorityCapture","schemaVersion":1,"runId":9,"sessionId":9,"process":100}\n' .. host)
        local records = {
            Host={authority=authority, run=9, session=9, identity=100},
            A={role="A", identity=102},
            B={role="B", identity=103}
        }
        if role == "B" then records.A.baselineEpoch = "1" end
        local record = records[role]
        record.stdout, record.capture_header = publish("client.log", client), {}
        record.capture = path.join(work, count .. "-absent.jsonl")
        local obs = observations.open(ctx, core)
        local function scan()
            assert(obs.authority(records.Host))
            return records.Host.latest_tick
        end
        local function append(raw)
            local stream = assert(io.open(authority, "ab"))
            stream:write(raw)
            assert(stream:close())
        end
        local function sample(signal)
            return startup.startup_sample(signal or signals[role], ANCHOR, record, records, obs)
        end
        local ok, failure = pcall(function()
            scan()
            exercise(sample, scan, append, record)
        end)
        assert(obs.close(), "fixture reader did not close")
        assert(ok, failure)
    end
    local function refuses(callback, reason)
        local ok, failure = pcall(callback)
        assert(not ok and tostring(failure):find(reason, 1, true), "wrong refusal: " .. tostring(failure))
    end
    local function refused(role, client, host, reason)
        fixture(role, client, host, function(sample) refuses(sample, reason) end)
    end

    local a_baseline, a_admitted = observed(1, 3000, "None", true), admission(2, 10, 1, 71, 2990)
    local a_before = commit(1, 2980)
    fixture("A", a_baseline, a_before, function(sample, scan, append)
        assert(sample() == nil, "absent admission did not wait")
        -- The admission arrives on the third scan, after a partial write.
        local scans, half = 0, math.floor(#a_admitted / 2)
        local found = startup.await(sample, function()
            scans = scans + 1
            if scans == 2 then append(a_admitted:sub(1, half))
            elseif scans == 3 then append(a_admitted:sub(half + 1)) end
            return scan()
        end, signals.A.ByTick, os.mclock() + 30000)
        assert(scans == 3 and found.epoch == "1" and found.tick == 3000 and found.owner == nil,
            "completed admission did not release the baseline")
    end)
    -- Waiting keeps both existing limits.
    fixture("A", a_baseline, a_before, function(sample, scan, append)
        refuses(function() startup.await(sample, scan, signals.A.ByTick, 0) end,
            "selected original observation unavailable")
        append(commit(2, signals.A.ByTick))
        refuses(function() startup.await(sample, scan, signals.A.ByTick, 0) end,
            "selected original observation unavailable")
        append(commit(3, signals.A.ByTick + 1))
        refuses(function() startup.await(sample, scan, signals.A.ByTick, os.mclock() + 30000) end,
            "selected original observation cutoff missed")
    end)
    refused("A", a_baseline, a_before .. admission(2, 10, 1, 71, 3001), "selected baseline precedes original admission")

    -- A contradiction already in the client log refuses with or without the row.
    for _, host in ipairs({a_before, a_before .. a_admitted}) do
        refused("A", observed(1, 3000, "Some(71)", true), host, "selected A baseline already owned")
        refused("A", a_baseline .. observed(1, 3001, "None", true), host, "ambiguous selected first baseline")
        refused("A", observed(1, 3000, "None", true, -90), host, "selected original baseline/setup differs")
        refused("A", observed(1, 3000, "None", true, -100, 1), host, "selected original baseline/setup differs")
        refused("A", observed(1, ANCHOR + 21, "None", true), host, "selected original baseline/setup differs")
    end

    local b_baseline = observed(2, 4700, "Some(71)", true)
    fixture("B", b_baseline, a_before .. a_admitted, function(sample, scan, append)
        assert(sample() == nil, "absent B admission did not wait")
        append(admission(3, 11, 2, 72, 4690))
        scan()
        assert(sample().epoch == "2", "completed B admission did not release the baseline")
    end)
    refused("B", observed(2, 4700, "Some(72)", true), a_before .. a_admitted,
        "selected B baseline does not observe original A ownership")
    refused("B", observed(2, 4700, "None", true), a_before .. a_admitted,
        "selected B baseline does not observe original A ownership")
    refused("B", b_baseline, a_before, "selected original A admission unavailable")

    fixture("A", a_baseline .. observed(1, ANCHOR + 30, "Some(71)", false), a_before .. a_admitted, function(sample, _, _, record)
        record.baselineEpoch = "1"
        assert(sample(signals.Owner).tick == ANCHOR + 30, "observed owner was not returned")
    end)
    return {absentThenAdmitted=true, cutoffRefused=true, watchdogRefused=true, contradictionsRefused=true}
end
