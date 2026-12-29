-- Each independent synthetic control uses only its fresh case directory.
local json = import("core.base.json", {anonymous = true})
local binary = {encoding = "binary"}
local leaf = "host.trace.jsonl.authority.jsonl"
local modes = {zero = "GameplayZero", impaired = "GameplayImpaired"}

local function require_refusal(message, action)
    local actual
    try {
        action,
        catch {function (err) actual = tostring(err) end}
    }
    assert(actual and actual:find(message, 1, true),
           "Expected " .. message .. ", observed " .. (actual or "acceptance"))
    return {refused = message}
end

local function save(dir, name, text)
    local file = path.join(dir, name)
    assert(not os.exists(file) and not os.islink(file), "Reused trial fixture")
    io.writefile(file, text, binary)
    return {path = file, sha = hash.sha256(file):upper()}
end

local function roles(run)
    return {
        {role = "Host", identity = run + 1, stop = "Clean", exit = 0, exitedAt = "fixture", authority = leaf},
        {role = "A", identity = run + 2, stop = "Clean", exit = 0, exitedAt = "fixture"},
        {role = "B", identity = run + 3, stop = "Clean", exit = 0, exitedAt = "fixture"}
    }
end

local function journal(dir, run, tick, leg, change)
    local rows = {
        {kind = "authorityCapture", schemaVersion = 1, runId = run, sessionId = run, process = run + 1},
        {kind = "laneCommit", tick = tick, sequence = 1, snapshotStatus = "observed",
         snapshot = run == 7 and {bodyId = 22} or {fixture = "native"}},
        {kind = "gameplayTrialEnd", tick = tick, finalTick = tick, sequence = 2, leg = leg, result = "finished"},
        {kind = "end", complete = true, stopComplete = true, lastTick = tick, attempted = 2, written = 2,
         droppedRecords = 0, incompleteTicks = 0, workerTelemetryDrops = 0}
    }
    if change == "omit-footer" then table.remove(rows) end
    local lines = {}
    for i, row in ipairs(rows) do lines[i] = json.encode(row) end
    return save(dir, leaf, table.concat(lines, "\n") .. (change == "omit-newline" and "" or "\n"))
end

local function authority(data, reader, spec, dir)
    local context = {mode = modes[spec.leg], dir = dir, run = 7, active = {}, records = roles(7)}
    if spec.change == "active-B" then context.active.B = {} end
    if spec.change == "string-exit-B" then context.records[3].exit = "0" end
    local pin = journal(dir, 7, 157, spec.leg, spec.change)
    local function resolve() return reader.closed(data, context, 100, 157) end
    if spec.refuse then return require_refusal(spec.refuse, resolve) end
    local result = resolve()
    for key, value in pairs(spec.expect) do assert(result.Finish[key] == value, "Unexpected " .. key) end
    assert(result.AuthoritySha256 == pin.sha and result.AuthorityLog == leaf, "Unexpected authority pin")
    return result
end

local function baseline(data, reader, spec, dir)
    local context = {dir = dir, identity = 7, mode = spec.mode, active = {}, records = {}, phases = {}}
    local bundle = {anchor = 900, logs = {}, clients = {}, rows = {}}
    for i, role in ipairs({"A", "B"}) do
        local stem, pid, player = "client-" .. role:lower(), 8 + i, 30 + i
        local tick = role == "A" and 100 or 105
        local record = {role = role, attempt = 1, identity = pid, log = stem .. ".log", trace = stem .. ".trace.jsonl",
                        baselineEpoch = pid, stop = "Clean"}
        context.records[i] = record
        context.phases[i] = {role = role, attempt = 1, process = pid, log = record.log, line = 2, tick = tick,
                             epoch = pid, signal = "supplemental-" .. role:lower() .. "-baseline"}
        local header = {kind = "capture", schemaVersion = 1, role = "client", runId = 7, sessionId = 7, process = pid}
        local owner = role == "A" and "None" or "Some(31)"
        local suffix = string.format(" epoch=%d tick=%d body_id=22", pid, tick)
        local stdout = "before\nclient_observation local_us=1" .. suffix .. " position_mm=[-100, 0, 0] owner=" ..
                       owner .. " revision=0 contacts=0 baseline=true\nclient_view phase=movement local_us=2" .. suffix .. "\n"
        bundle.logs[role] = record.log
        bundle.clients[role] = {run = 7, session = 7, process = pid, player = player, peer = player + 10,
                                epoch = pid, stdout = stdout}
        table.insert(bundle.rows, {kind = "admittedPeer", epoch = pid, player = player, peer = player + 10,
                                   tick = tick - 1, sequence = 2 * pid})
        table.insert(bundle.rows, {kind = "publishState", epoch = pid, peer = player + 10, tick = tick,
                                   sequence = 2 * pid + 1, state = {bodyId = 22, owner = role == "B" and 31 or json.purenull,
                                   revision = 0, contacts = 0, positionMm = {-100, 0, 0}}})
        save(dir, record.log, stdout)
        if role == "B" and spec.change == "header-from-A" then
            save(dir, record.trace, io.readfile(path.join(dir, context.records[1].trace), binary))
        else
            save(dir, record.trace, json.encode(header) .. "\n")
        end
    end
    if spec.change == "omit-B" then table.remove(context.phases)
    elseif spec.change == "duplicate-B" then table.insert(context.phases, context.phases[2])
    elseif spec.change == "line-one-B" then context.phases[2].line = 1
    elseif spec.change == "attempt-two-B" then context.records[2].attempt = 2 end
    local function resolve() return reader.resolve(data, context) end
    if spec.refuse then return require_refusal(spec.refuse, resolve) end
    local proof = data.decode(json.encode(resolve()), "launcher baseline projection")
    for role, expected in pairs(spec.expect) do
        assert(proof[role].Record.identity == expected.process and proof[role].Header.process == expected.process,
               "Unexpected original " .. role .. " process")
        for key, value in pairs(expected) do
            assert(proof[role].Phase[key] == value, "Unexpected original " .. role .. " phase " .. key)
        end
    end
    reader.compare(proof, bundle, 22)
    return proof
end

local function documents(work, leg, change)
    local zero = leg == "zero"
    local run, anchor, tick = zero and 100 or 300, zero and 188 or 1188, zero and 1057 or 2057
    local mode, label = modes[leg], "synthetic-" .. leg
    local dir = path.join(work, "data-" .. leg)
    os.mkdir(dir)
    local original = journal(dir, run, tick, leg)
    local reviewed = {Leg = leg, Run = run, Host = run + 1, RunId = label, LauncherAnchor = anchor,
                      PlanSha256 = string.rep("F", 64)}
    local handoff = {
        status = "host-bound", mode = mode, run = label, NormalIdentitySetup = true, DeadlinesMet = true,
        TerminalComplete = true, authorityLog = leaf, authoritySha256 = original.sha, Baselines = {},
        observedFinish = {Kind = "gameplayTrialEnd", Run = run, Session = run, HostProcess = run + 1,
                          Mode = mode, Leg = leg, Tick = tick, FinalTick = tick, SourceSequence = 2,
                          LaneCommitSequence = 1, Result = "finished", AuthorityClosed = true}
    }
    for _, role in ipairs({"A", "B"}) do
        handoff.Baselines[role] = {Record = {role = role}, Phase = {signal = "synthetic-" .. role}, Header = {kind = "capture"}}
    end
    if change == "sequence-three" then handoff.observedFinish.SourceSequence = 3
    elseif change == "string-terminal" then handoff.TerminalComplete = "true"
    elseif change == "omit-B" then handoff.Baselines.B = nil end
    local launcher = {schemaVersion = 1, mode = mode, runId = label, sessionId = run, anchorTick = anchor,
                      materializedPlanSha256 = reviewed.PlanSha256, processes = roles(run), trialHandoff = handoff}
    local published = save(dir, "launcher.json", json.encode(launcher))
    local receipt = {run = label, mode = mode, sessionId = run, result = "pass", exitCode = 0,
                     evidenceLayer = "gameplay-trial-launcher-collection", launcher = "launcher.json",
                     materializedPlanSha256 = reviewed.PlanSha256, launcherSha256 = published.sha}
    return {authority = original, launcher = published, receipt = save(dir, "receipt.json", json.encode(receipt))}, reviewed
end

local function descriptor(data, reader, spec, dir)
    local files, reviewed = documents(dir, spec.leg, spec.change)
    if spec.change == "swap-launcher" or spec.change == "swap-authority" then
        local other = documents(dir, "impaired")
        if spec.change == "swap-launcher" then files.launcher = other.launcher else files.authority = other.authority end
    elseif spec.change == "append-space" then
        local file = files.launcher.path
        io.writefile(file, io.readfile(file, binary) .. " ", binary)
    elseif spec.change == "wrap-leg" then
        reviewed.Leg = {reviewed.Leg}
    end
    local function resolve() return reader.descriptor(data, files, reviewed) end
    if spec.refuse then return require_refusal(spec.refuse, resolve) end
    local result = resolve()
    assert(result.TerminalComplete == spec.expect.TerminalComplete and
           result.observedFinish.FinalTick == spec.expect.FinalTick and
           result.Baselines.B.Record.role == spec.expect.role, "Descriptor lost original published fields")
    return result
end

local function ownership(session, spec)
    local context = {}
    local adapter = {BeforeB = "before-b", Signals = {["before-b"] = "ownership"}}
    adapter.host_tick = function(current) return current.tick end
    adapter.wait_signal = function(current, name, signal, seconds)
        assert(current == context and name == "before-b" and signal == "ownership", "Unexpected ownership route")
        return seconds
    end
    for _, sample in ipairs(spec.samples) do
        context.tick = sample.current
        assert(session.wait_for_ownership(context, {AnchorTick = spec.anchor}, adapter) == sample.seconds,
               "Unexpected trial pre-start wait")
    end
    return require_refusal(spec.hold, session.collect)
end

function check(ctx, row, spec, case_dir)
    local options = {rootdir = ctx.root, anonymous = true}
    local data = import("tools.pipeline.core.data", options)
    if spec.kind == "ownership" or spec.kind == "companions" then
        local session = import("tools.pipeline.domains.launch.trial_session", options)
        if spec.kind == "ownership" then return ownership(session, spec) end
        local providers = {}
        if spec.native then
            providers["Get-LiveManagedTrialNativeObservation"] = function() raise("Observation must remain inert") end
        end
        return require_refusal(spec.refuse, function() session.require_companions(providers) end)
    elseif spec.kind == "baseline" then
        return baseline(data, import("tools.pipeline.domains.launch.trial_baselines", options), spec, case_dir)
    end
    local reader = import("tools.pipeline.domains.launch.trial_authority", options)
    if spec.kind == "authority" then return authority(data, reader, spec, case_dir) end
    assert(spec.kind == "descriptor", "Unknown trial closure control")
    return descriptor(data, reader, spec, case_dir)
end
