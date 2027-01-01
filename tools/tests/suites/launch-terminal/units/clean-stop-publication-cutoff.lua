local error = import("lib.lua.error", {anonymous = true})
-- Callable through the launch-terminal xmake case environment after review and release.
-- Read the actual checkout launcher through check(ctx, work); inputs are pinned by the released collector.
local function section(source, first_line, next_line)
    local first = assert(source:find(first_line, 1, true), "Missing provider section: " .. first_line)
    local after = assert(source:find(next_line, first + #first_line, true), "Missing provider boundary: " .. next_line)
    assert(not source:find(first_line, after, true), "Ambiguous provider section: " .. first_line)
    return source:sub(first, after - 1)
end

local function stop_factory(source)
    local names = {
        "assert", "ipairs", "math", "pcall", "table", "tonumber", "type",
        "budget", "connection", "core", "ctx", "deadline", "input", "json",
        "label", "obs", "observed_actor", "observed_host", "os", "path",
        "phases", "provider", "records", "requests", "run", "steady", "visual"
    }
    local code = {"function(env)"}
    for _, name in ipairs(names) do
        table.insert(code, "local " .. name .. " = env." .. name)
    end
    table.insert(code, "local " .. section(source, "function pending_quit(plan,step,role)",
        "-- The client's exit is what the 10 s connection limit bounds"))
    table.insert(code, section(source, "    local function cutoff_observed(",
        "    obs.on_authority=function(row)"))
    table.insert(code, section(source, "    function provider.request_stop(role,mode)",
        "    function provider.diagnostics(role,pid)"))
    table.insert(code, "return provider.request_stop\nend")
    return assert(table.concat(code, "\n"):deserialize(), "Could not compile the original stop provider")
end

local function check_case(factory, protected_call, case)
    local role = case.role or "B"
    local mode = case.mode or "Full"
    local stop_mode = case.stop_mode or "Clean"
    local cutoff = 4721
    local step = {Action = "Stop", Role = role, Mode = stop_mode}
    if case.unbounded then
        step.PendingConnection = case.pending
    else
        step.BeforeTick = cutoff
    end

    local client = {attempt = 1, directory = "actor", native_capture = "fixture-capture", pid = 11}
    if not case.pending then client.baselineEpoch = "7" end
    local host = {latest_tick = case.initial or 4558}
    if role == "Host" then client.latest_tick = host.latest_tick; host = client end
    local records = {[role] = client}
    if not case.pending then records.Host = host end
    local phases = {}
    if case.protocol_refusal then phases["protocol-refusal"] = true end
    local launch_record
    if not case.no_record then launch_record = {} end
    if case.record_value ~= nil then launch_record = case.record_value end
    local prior_history, prior_row
    if case.prior_history then
        prior_row = {scope = "prior-sentinel", token = 17, status = "published"}
        prior_history = {prior_row}
        launch_record.daybreakCleanStopPublicationHistory = prior_history
    elseif case.history_value ~= nil then
        launch_record.daybreakCleanStopPublicationHistory = case.history_value
    end
    local requests = {[role] = {quit = "actor/quit"}}
    local provider = {current_step = step, plan = {Steps = {step}, AnchorTick = 2701}, ops = {}}
    local frame = {}
    local calls, clock, clock_reads = {}, 1000, 0
    local budgets, writes, reads, clock_hooks, diagnostic_throws = 0, 0, 0, 0, 0
    local exit_present, return_stamp_throws = false, 0

    local function event(name)
        table.insert(calls, name)
        if case.fail_at == name then error("fixture " .. name .. " refused", 0) end
    end

    local function mclock()
        clock_reads = clock_reads + 1
        -- First clock after the post-scan budget. In v2 this is the
        -- prewrite stamp. In v1 it occurs after the strict guard.
        if budgets == 4 and clock_hooks == 0 and (case.advance_at_stamp or case.throw_at_stamp) then
            clock_hooks = 1
            if case.throw_at_stamp then error("fixture diagnostic clock refused", 0) end
            host.latest_tick = cutoff
        end
        if case.throw_return_stamp and client.stop_requested and return_stamp_throws == 0 then
            return_stamp_throws = 1
            error("fixture return stamp refused", 0)
        end
        return clock
    end

    local function budget()
        budgets = budgets + 1
        event("budget" .. budgets)
    end

    function provider.ops.check()
        event("check")
    end

    local obs = {decimal = tostring, fields = {}}
    function obs.authority(row)
        assert(row == host)
        event("authority")
    end
    function obs.stdout(row)
        assert(row == host)
        event("stdout")
        row.latest_tick = case.tick
        if case.replacement then phases["overlap-retired-old-generation"] = {retired = {epoch = 7}} end
    end

    local function observe(record, fields)
        assert(record == client and fields == obs.fields and host.latest_tick == 4558)
        event("visual")
        if not case.missing_visual then return frame end
    end

    local function write(file, value)
        assert(file == "actor/quit" and value == "")
        writes = writes + 1
        if step.BeforeTick then
            -- The test records dispatch before checking the observed tick.
            assert(host.latest_tick < cutoff, "Writer invoked at/after cutoff")
        end
        assert(client.visual == frame or case.pending or case.protocol_refusal or role == "Host" or case.steady)
        if case.replacement then
            assert(client.replaced and client.replaced.epoch == 7 and client.replaced.variant == "fixture-variant")
        end
        event("write")
        exit_present = true
    end

    local function read(file)
        assert(file == "actor/exit.json" and exit_present and client.stop_requested)
        reads = reads + 1
        event("read")
        return {capture = case.bad_capture and "wrong-capture" or client.native_capture,
            pid = case.bad_pid and 12 or client.pid, code = case.bad_terminal and 1 or 0}
    end

    local injected_ctx = {launch_record = launch_record}
    local request_stop = factory({
        assert = assert, ipairs = ipairs, math = math, pcall = protected_call, table = table, tonumber = tonumber,
        type = type, budget = budget, connection = {write = write}, core = {read = read, array = function(values)
            if case.throw_cutoff_diagnostic and launch_record.daybreakCleanStopPublicationHistory then
                diagnostic_throws = diagnostic_throws + 1
                error("fixture cutoff sink refused", 0)
            end
            return values
        end},
        ctx = injected_ctx, deadline = case.missing_visual and 1100 or 100000,
        input = {mode = mode, variant = case.variant or "fixture-variant"}, label = "fixture-label", run = "fixture-run",
        obs = obs, observed_actor = function(actor) return {role = actor} end,
        observed_host = function() return {tick = host.latest_tick} end,
        os = {
            exists = function(file)
                assert(file == "actor/quit" or file == "actor/exit.json")
                return false
            end,
            isfile = function(file) assert(file == "actor/exit.json"); return exit_present end,
            mclock = mclock,
            sleep = function(ms)
                assert(ms == 100 and case.missing_visual)
                event("sleep")
                clock = clock + ms
            end
        },
        path = {join = function(parent, child) return parent .. "/" .. child end},
        steady = case.steady and {check_window = function(anchor, tick)
            assert(anchor == 2701 and tick == 4558)
            event("steady")
        end} or nil,
        phases = phases, provider = provider, records = records, requests = requests, visual = {observe = observe}
    })

    local ok, result = protected_call(request_stop, role, stop_mode)
    assert(injected_ctx.launch_record == launch_record, case.name .. ": injected launch record was replaced")
    local function expect(value, message)
        assert(value, case.name .. ": " .. message)
    end
    if case.failure then
        expect(not ok and tostring(result):find(case.failure, 1, true), "unexpected outcome: " .. tostring(result))
    else
        expect(ok and result == true, "success did not return true: " .. tostring(result))
    end
    expect(table.concat(calls, " ") == case.calls, "unexpected order: " .. table.concat(calls, " "))
    expect(writes == (case.writes or 0) and reads == (case.reads or 0), "write/read count differs")
    expect(client.stop_requested == (case.credit and true or nil) and
           client.stop_mode == (case.credit and stop_mode or nil), "stop credit differs")
    expect(clock_hooks == (case.hook_count or 0), "diagnostic clock control did not reach its target")
    expect(diagnostic_throws == (case.throw_cutoff_diagnostic and 1 or 0), "cutoff sink control did not reach its target")
    expect(return_stamp_throws == (case.throw_return_stamp and 1 or 0), "return stamp control did not reach its target")
    expect(client.exit_seen_ms == (case.reads and 1000 or nil), "terminal observation time differs")
    if case.clock_reads then expect(clock_reads == case.clock_reads, "clock read count differs") end

    if case.record_value ~= nil then
        expect(launch_record == case.record_value, "malformed launch record was changed")
    end
    local history
    if type(launch_record) == "table" then history = launch_record.daybreakCleanStopPublicationHistory end
    if case.history_value ~= nil then
        expect(history == case.history_value, "malformed history destination was changed")
    end
    if type(history) ~= "table" then history = {} end
    local previous = case.prior_history and 1 or 0
    expect(#history == previous + (case.history and 1 or 0), "history row count differs")
    if case.prior_history then
        expect(history == prior_history and history[1] == prior_row and
               prior_row.scope == "prior-sentinel" and prior_row.token == 17 and prior_row.status == "published",
               "prior history row was replaced or changed")
        local fields = 0
        for _ in pairs(prior_row) do fields = fields + 1 end
        expect(fields == 3, "prior history row acquired fields")
    end
    if case.history then
        local row = history[previous + 1]
        expect(row.schemaVersion == 1 and row.scope == "clean-stop-publication" and
               row.clock == "xmake-os.mclock-ms" and row.ordinal == previous + 1 and row.role == role and
               row.attempt == 1 and row.cutoff == cutoff and row.enteredMs == 1000, "history identity differs")
        expect(row.visualEnteredMs == (case.visual_start and 1000 or nil) and
               row.visualReturnedMs == (case.visual_ok and 1000 or nil), "visual stamps differ")
        expect(row.freshSampleObservedMs == (case.scan_ok and 1000 or nil) and
               row.hostTick == (case.scan_ok and case.tick or nil) and
               row.hostSampleTime == (case.scan_ok and "unavailable" or nil), "retained sample differs")
        expect(row.prewriteGuardEnteredMs == (case.guard_stamp and 1000 or nil) and
               row.quitWriteEnteredMs == nil, "guard/write-entry stamps differ")
        local publication_recorded = case.credit and not case.throw_return_stamp
        expect(row.quitWriteReturnedMs == (publication_recorded and 1000 or nil) and
               row.status == (publication_recorded and "published" or "entered"), "publication completion differs")
    end

    local cutoffs = type(launch_record) == "table" and launch_record.daybreakDiagnostics or {}
    expect(#cutoffs == (case.cutoff_tick and 1 or 0), "cutoff receipt count differs")
    if case.cutoff_tick then
        local row = cutoffs[1]
        expect(row.category == "registered-cutoff" and row.name == "Stop" and row.requestedRole == role and
               row.cutoff == cutoff and row.comparison == "exclusive BeforeTick reached" and
               row.hostObservation.tick == case.cutoff_tick, "cutoff receipt differs")
    end
end

local function exercise(source)
    assert(type(source) == "string", "Expected reviewed v2 provider source bytes")
    local factory = stop_factory(source)
    local protected_call = import("lib.lua.pcall", {anonymous = true})
    local visual = "budget1 budget2 visual"
    local refreshed = visual .. " budget3 check authority stdout budget4"
    local published = refreshed .. " write read"
    local full_cutoff = "original Full operation cutoff elapsed"
    local cases = {
        {name = "one tick before", tick = 4720, calls = published, writes = 1, reads = 1, credit = true,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true, replacement = true},
        {name = "exact cutoff", tick = 4721, calls = refreshed, failure = full_cutoff, cutoff_tick = 4721,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "past cutoff", tick = 4722, calls = refreshed, failure = full_cutoff, cutoff_tick = 4722,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "missing fresh tick", calls = refreshed, failure = full_cutoff,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "tick advances at prewrite stamp", tick = 4720, advance_at_stamp = true, hook_count = 1,
            calls = refreshed, failure = full_cutoff, cutoff_tick = 4721,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "visual missing", tick = 4720, missing_visual = true, calls = visual .. " sleep",
            failure = "original joined framebuffer evidence missing", history = true, visual_start = true},
        {name = "visual throws", tick = 4720, fail_at = "visual", calls = visual,
            failure = "fixture visual refused", history = true, visual_start = true},
        {name = "budget before refresh refuses", tick = 4720, fail_at = "budget3", calls = visual .. " budget3",
            failure = "fixture budget3 refused", history = true, visual_start = true, visual_ok = true},
        {name = "supervisor refuses", tick = 4720, fail_at = "check", calls = visual .. " budget3 check",
            failure = "fixture check refused", history = true, visual_start = true, visual_ok = true},
        {name = "scan throws", tick = 4720, fail_at = "stdout", calls = visual .. " budget3 check authority stdout",
            failure = "fixture stdout refused", history = true, visual_start = true, visual_ok = true},
        {name = "budget after refresh refuses", tick = 4720, fail_at = "budget4", calls = refreshed,
            failure = "fixture budget4 refused", history = true, visual_start = true, visual_ok = true, scan_ok = true},
        {name = "writer throws", tick = 4720, fail_at = "write", calls = refreshed .. " write", writes = 1,
            failure = "fixture write refused", history = true, visual_start = true, visual_ok = true,
            scan_ok = true, guard_stamp = true},
        {name = "terminal differs", tick = 4720, bad_terminal = true, calls = published,
            failure = "original clean terminal differs", writes = 1, reads = 1, credit = true,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "absent history permits valid write", tick = 4720, no_record = true, calls = published,
            writes = 1, reads = 1, credit = true},
        {name = "stamp throws and valid write proceeds", tick = 4720, throw_at_stamp = true, hook_count = 1,
            calls = published, writes = 1, reads = 1, credit = true,
            history = true, visual_start = true, visual_ok = true, scan_ok = true},
        {name = "return stamp throws and terminal still verifies", tick = 4720, throw_return_stamp = true,
            calls = published, writes = 1, reads = 1, credit = true,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "stamp and cutoff sink throw on refusal", tick = 4721, throw_at_stamp = true, hook_count = 1,
            throw_cutoff_diagnostic = true, calls = refreshed, failure = full_cutoff,
            history = true, visual_start = true, visual_ok = true, scan_ok = true},
        {name = "unbounded joined clean", unbounded = true, calls = visual .. " write read", clock_reads = 4,
            writes = 1, reads = 1, credit = true},
        {name = "hostless pending clean", role = "A", unbounded = true, pending = true,
            calls = "budget1 write read", clock_reads = 2, writes = 1, reads = 1, credit = true},
        {name = "crash still eligible", role = "BClean", stop_mode = "Crash", initial = 4720,
            calls = "budget1", clock_reads = 0, credit = true},
        {name = "crash exact cutoff", role = "BClean", stop_mode = "Crash", initial = 4721,
            calls = "budget1", clock_reads = 0, failure = "original crash baseline/window not eligible"},
        {name = "projected Rejoin refusal", mode = "RejoinVariant", tick = 4721,
            calls = refreshed, failure = "original stop cutoff elapsed", cutoff_tick = 4721,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "projected Protocol refusal", mode = "Protocol", role = "Incompatible", protocol_refusal = true,
            tick = 4721, calls = "budget1 budget2 check authority stdout budget3",
            failure = "original stop cutoff elapsed", cutoff_tick = 4721, history = true, scan_ok = true, guard_stamp = true},
        {name = "terminal capture differs", tick = 4720, bad_capture = true, calls = published,
            failure = "original clean terminal differs", writes = 1, reads = 1, credit = true,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "terminal PID differs", tick = 4720, bad_pid = true, calls = published,
            failure = "original clean terminal differs", writes = 1, reads = 1, credit = true,
            history = true, visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "prior history survives publication", tick = 4720, prior_history = true, calls = published,
            writes = 1, reads = 1, credit = true, history = true,
            visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "prior history survives cutoff refusal", tick = 4721, prior_history = true, calls = refreshed,
            failure = full_cutoff, cutoff_tick = 4721, history = true,
            visual_start = true, visual_ok = true, scan_ok = true, guard_stamp = true},
        {name = "boolean launch record stays diagnostic only", tick = 4720, record_value = false,
            calls = published, writes = 1, reads = 1, credit = true},
        {name = "numeric launch record stays diagnostic only", tick = 4720, record_value = 7,
            calls = published, writes = 1, reads = 1, credit = true},
        {name = "string launch record stays diagnostic only", tick = 4720, record_value = "malformed",
            calls = published, writes = 1, reads = 1, credit = true},
        {name = "boolean history stays diagnostic only", tick = 4720, history_value = false,
            calls = published, writes = 1, reads = 1, credit = true},
        {name = "numeric history stays diagnostic only", tick = 4720, history_value = 7,
            calls = published, writes = 1, reads = 1, credit = true},
        {name = "string history stays diagnostic only", tick = 4720, history_value = "malformed",
            calls = published, writes = 1, reads = 1, credit = true},
        {name = "Host unbounded clean", role = "Host", unbounded = true,
            calls = "budget1 write read", clock_reads = 2, writes = 1, reads = 1, credit = true},
        {name = "Host bounded clean", role = "Host", tick = 4720,
            calls = "budget1 budget2 check authority stdout budget3 write read", clock_reads = 6,
            writes = 1, reads = 1, credit = true, history = true, scan_ok = true, guard_stamp = true},
        {name = "Host bounded equality refuses", role = "Host", tick = 4721,
            calls = "budget1 budget2 check authority stdout budget3", clock_reads = 4,
            failure = full_cutoff, cutoff_tick = 4721, history = true, scan_ok = true, guard_stamp = true},
        {name = "Steady unbounded clean", mode = "Steady", steady = true, unbounded = true,
            calls = "budget1 steady write read", clock_reads = 2, writes = 1, reads = 1, credit = true},
        {name = "Steady bounded clean", mode = "Steady", steady = true, tick = 4720,
            calls = "budget1 steady budget2 check authority stdout budget3 write read", clock_reads = 6,
            writes = 1, reads = 1, credit = true, history = true, scan_ok = true, guard_stamp = true},
        {name = "Steady bounded equality refuses", mode = "Steady", steady = true, tick = 4721,
            calls = "budget1 steady budget2 check authority stdout budget3", clock_reads = 4,
            failure = full_cutoff, cutoff_tick = 4721, history = true, scan_ok = true, guard_stamp = true}
    }
    for _, case in ipairs(cases) do check_case(factory, protected_call, case) end
    return #cases
end

function check(ctx, work)
    local file = path.join(ctx.root, "tools/pipeline/domains/daybreak/launch.lua")
    local source = assert(io.readfile(file, {encoding = "binary"}), "Actual Daybreak launcher source missing")
    assert(exercise(source) == 39, "Expected all 39 Clean-stop publication controls")
    return true
end
