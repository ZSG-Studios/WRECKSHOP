-- A moving-owner input may cite any confirmed tick inside its six-tick lead,
-- provided the same client had already logged that snapshot.
local TARGET = 4150

function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local core = import("tools.pipeline.core.data", opts)
    local observations = import("tools.pipeline.domains.daybreak.observations", opts)
    local moving = import("tools.pipeline.domains.daybreak.moving_rejoin", opts)
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local function snapshot(tick)
        return "client_observation local_us=5 epoch=2 tick=" .. tick .. " body_id=1 position_mm=[100,0,0]"
            .. " owner=Some(71) revision=2 contacts=1 baseline=false\n"
    end
    local function input(confirmed, target, action, epoch)
        return string.format("client_input local_us=6 epoch=%d sequence=9 confirmed_tick=%d target_tick=%d action=%s\n",
            epoch or 2, confirmed, target or TARGET, action or "right")
    end

    local count = 0
    local function offer(text)
        count = count + 1
        local record = {role="A", identity=102, baselineEpoch="2", capture_header={}}
        record.stdout = path.join(work, count .. "-client.log")
        io.writefile(record.stdout, text, {encoding="binary"})
        local obs = observations.open(ctx, core)
        local ok, result = pcall(function()
            return moving.offer(record, obs.stdout(record), "9", TARGET, "right")
        end)
        assert(obs.close(), "fixture reader did not close")
        return ok, result
    end
    local function refuses(text, reason)
        local ok, failure = offer(text)
        assert(not ok and tostring(failure):find(reason, 1, true), "wrong refusal: " .. tostring(failure))
    end

    for confirmed = TARGET - 6, TARGET - 1 do
        local raw = input(confirmed)
        local ok, found = offer(snapshot(confirmed) .. raw)
        assert(ok, found)
        assert(found.Raw == raw:sub(1, -2) and found.Ref:sub(-2) == ":2", "accepted offer lost its original line")
    end
    local differs = "moving-owner actual offer differs or duplicated"
    for _, confirmed in ipairs({TARGET - 7, TARGET, TARGET + 1}) do
        refuses(snapshot(confirmed) .. input(confirmed), differs)
    end
    local valid = snapshot(TARGET - 5) .. input(TARGET - 5)
    refuses(valid .. input(TARGET - 5), differs)
    refuses(snapshot(TARGET - 5) .. input(TARGET - 5, TARGET + 1), differs)
    refuses(snapshot(TARGET - 5) .. input(TARGET - 5, TARGET, "left"), differs)
    refuses(snapshot(TARGET - 6) .. input(TARGET - 5), "missing moving-owner offered snapshot")
    refuses(input(TARGET - 5) .. snapshot(TARGET - 5), "moving-owner offer precedes its confirmed snapshot")
    refuses(snapshot(TARGET - 5) .. input(TARGET - 5, TARGET, "right", 1), "moving-owner original offer absent")
    return {leadsAccepted=6, outsideRefused=3, contradictionsRefused=6}
end
