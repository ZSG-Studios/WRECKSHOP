-- Drives the production signal wait on a simulated clock. The H11 recovery tail
-- lies past the anchor, so its budget must run from its own tick (WS-143).
local ANCHOR, JOINED, START = 2726, 300, 1000

-- The wait is a closure of the provider. The copy keeps its exact lines and
-- supplies only the names that it captures.
local function production_wait(ctx, work, env)
    local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains/daybreak/launch.lua"), {encoding="binary"})
    local first = assert(source:find("    local function wait_signal(name,signal,ops)", 1, true), "production wait missing")
    local last = assert(source:find("    local barrier_count,", first, true), "production wait end missing")
    assert(not source:find("local function wait_signal(", first + 10, true), "ambiguous production wait")
    local module = [[
local json=import("core.base.json",{anonymous=true})
function build(env)
    local os,deadline,records,provider,obs,phases=env.os,env.deadline,env.records,env.provider,env.obs,{}
    local budget,scan,cutoff_observed=env.budget,env.scan,env.cutoff_observed
]] .. source:sub(first, last - 1) .. [[
    return wait_signal
end
]]
    io.writefile(path.join(work, "signal_wait_fixture.lua"), module, {encoding="binary"})
    return import("signal_wait_fixture", {rootdir=work, anonymous=true, nocache=true}).build(env)
end

function check(ctx, work)
    local core = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local stock = core.read(path.join(ctx.root, "tools/pipeline/domains/gameplay/plan/stock.json"))
    local offset = 0
    for _, sample in ipairs(stock.Samples) do
        if sample.Tick and sample.Tick > offset then offset = sample.Tick end
    end
    local tail = {Kind="ConfirmedTick", SourceRole="Host", Tick=ANCHOR + offset}
    local reach = (tail.Tick - JOINED) * 1000 / 60
    assert(reach > 30000 + (ANCHOR - JOINED) * 1000 / 60, "stock tail no longer passes the anchor allowance")

    -- The Host commits 60 ticks each second until options.stall, except options.absent.
    local count = 0
    local function run(name, signal, options)
        count = count + 1
        local folder = path.join(work, tostring(count))
        os.mkdir(folder)
        local now, last, observed = START, JOINED, {}
        local host = {latest_tick=JOINED}
        local obs = {commits={}, client_rows=function() return {} end}
        local deadline = START + (options.deadline or 300000)
        local wait = production_wait(ctx, folder, {
            os={mclock=function() return now end, sleep=function(ms) now = now + ms end},
            deadline=deadline, records={Host=host, A={}}, provider={plan={AnchorTick=ANCHOR}}, obs=obs,
            budget=function() assert(now < deadline, "simulated deadline elapsed") end,
            scan=function()
                local tick = math.min(options.stall or math.huge, JOINED + math.floor((now - START) * 60 / 1000))
                for value = last + 1, tick do
                    if value ~= options.absent then obs.commits[value] = {tick=value} end
                end
                last, host.latest_tick = tick, tick
            end,
            cutoff_observed=function(_, _, cutoff, _, _, category)
                table.insert(observed, {cutoff=cutoff, category=category})
            end
        })
        local ok, result = pcall(function() return wait(name, signal, {check=function() end}) end)
        return {ok=ok, result=result, elapsed=now - START, observed=observed}
    end
    local function refused(outcome, reason, cutoff, category)
        assert(not outcome.ok and tostring(outcome.result):find(reason, 1, true),
            "wrong refusal: " .. tostring(outcome.result))
        assert(#outcome.observed == 1 and outcome.observed[1].cutoff == cutoff and
            outcome.observed[1].category == category, "refusal lost its cutoff observation")
    end
    local function ended(outcome, limit)
        assert(outcome.elapsed >= limit and outcome.elapsed < limit + 25,
            string.format("wait ended after %s ms, not %s ms", outcome.elapsed, limit))
    end
    local name = "h11-original-stock-recovery-tail"
    local missing = "original registered phase was not observed: "

    local reached = run(name, tail, {})
    assert(reached.ok, "recovery tail was not awaited: " .. tostring(reached.result))
    assert(reached.result.tick == tail.Tick, "another tick answered the recovery tail")
    ended(reached, reach)

    -- The allowance past the signal stays 30 s, and the session deadline still caps it.
    local stalled = run(name, tail, {stall=tail.Tick - 1})
    refused(stalled, missing .. name, tail.Tick, "observation-wait-exhausted")
    ended(stalled, reach + 30000)
    local capped = run(name, tail, {deadline=90000})
    refused(capped, missing .. name, tail.Tick, "observation-wait-exhausted")
    ended(capped, 90000)

    -- A Host that passes the tick without its commit is refused at once.
    local passed = run(name, tail, {absent=tail.Tick})
    refused(passed, "original Host passed registered cutoff: " .. name, tail.Tick, nil)
    assert(passed.elapsed < reach + 1000, "passed cutoff kept waiting")

    -- A first baseline has only a cutoff. Its wait still runs from the anchor.
    local baseline = run("h11-original-a-baseline", {Kind="FirstBaseline", SourceRole="A", ByTick=1799}, {})
    refused(baseline, missing .. "h11-original-a-baseline", 1799, "observation-wait-exhausted")
    ended(baseline, 30000 + (ANCHOR - JOINED) * 1000 / 60)
    return {tailTick=tail.Tick, tailMs=reached.elapsed, stalledMs=stalled.elapsed, cappedMs=capped.elapsed,
        baselineMs=baseline.elapsed}
end
