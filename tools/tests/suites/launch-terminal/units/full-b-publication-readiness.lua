function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local core = import("tools.pipeline.core.data", opts)
    local observations = import("tools.pipeline.domains.daybreak.observations", opts)
    local readiness = import("tools.pipeline.domains.gameplay.session.full_publication", opts)
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local prefix = '{"kind":"authorityCapture","schemaVersion":1,"runId":9,"sessionId":9,"process":100}\n'
        .. '{"kind":"laneCommit","sequence":1,"tick":1300,"snapshotStatus":"observed","snapshot":{}}\n'
        .. '{"kind":"admittedPeer","sequence":2,"peer":10,"epoch":1,"player":71,"tick":4001}\n'
        .. '{"kind":"admittedPeer","sequence":3,"peer":9007199254740992,"epoch":2,"player":72,"tick":4750}\n'
        .. '{"kind":"laneCommit","sequence":4,"tick":4755,"snapshotStatus":"observed","snapshot":{}}\n'
    local function publication(sequence, peer, epoch)
        return '{"kind":"publishState","sequence":' .. sequence .. ',"peer":' .. peer
            .. ',"epoch":' .. epoch .. ',"tick":4755,"state":{"bodyId":1,"owner":71,"revision":2,'
            .. '"contacts":1,"positionMm":[100,0,0]}}'
    end
    local original = publication(5, "9007199254740992", 2)
    local plan = {AnchorTick=4000, AnchorSourceTick=1300, Signals={["b-first-join"]={ByTick=4784}}}

    local function fixture(name, rows, exercise)
        local authority = path.join(work, name .. ".jsonl")
        local stdout = path.join(work, name .. ".log")
        io.writefile(authority, prefix .. rows, {encoding="binary"})
        io.writefile(stdout, "client_observation local_us=5 epoch=2 tick=4755 body_id=1 position_mm=[100,0,0]"
            .. " owner=Some(71) revision=2 contacts=1 baseline=true\n", {encoding="binary"})
        local records = {
            Host={authority=authority, run=9, session=9, identity=100},
            A={baselineEpoch="1"},
            B={role="B", identity=102, baselineEpoch="2", stdout=stdout, capture_header={}}
        }
        local obs = observations.open(ctx, core)
        assert(obs.authority(records.Host))
        local baseline = assert(obs.stdout(records.B)[1])
        local function ready(now)
            return readiness.ready(obs, records, baseline, plan, now or 1, 10)
        end
        local ok, failure = pcall(exercise, ready, obs, records)
        assert(obs.close(), "fixture reader did not close")
        assert(ok, failure)
    end
    local function refuses(check, reason)
        local ok, failure = pcall(check)
        assert(not ok and tostring(failure):find(reason, 1, true), "wrong refusal: " .. tostring(failure))
    end

    fixture("buffered", original, function(ready, obs, records)
        assert(not ready(), "unterminated publication authorized submission")
        local stream = assert(io.open(records.Host.authority, "ab"))
        stream:write("\n")
        assert(stream:close())
        assert(obs.authority(records.Host))
        assert(ready(), "completed original publication did not authorize submission")
        records.Host.latest_tick = 5214
        refuses(ready, "missed B cutoff")
    end)
    fixture("absent", "", function(ready, _, records)
        assert(not ready(), "absent publication authorized submission")
        refuses(function() ready(10) end, "publication watchdog expired")
        records.Host.latest_tick = 5214
        refuses(ready, "missed B cutoff")
    end)
    fixture("contradictory", publication(5, "9007199254740993", 2) .. "\n", function(ready)
        refuses(ready, "contradictory original Full B publication")
    end)
    fixture("duplicate", original .. "\n" .. publication(6, "9007199254740992", 2) .. "\n", function(ready)
        refuses(ready, "duplicate original Full B publication")
    end)
    fixture("mixed", original .. "\n" .. publication(6, "9007199254740992", 3) .. "\n", function(ready)
        refuses(ready, "contradictory original Full B publication")
    end)
    return {bufferedThenReady=true, absentRefused=true, lateRefused=true, contradictoryRefused=true, duplicateRefused=true}
end
