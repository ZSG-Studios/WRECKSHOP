-- Closed, local readback only. Never invoke a process or an observation provider.
local modes = {zero = "GameplayZero", impaired = "GameplayImpaired"}
local authority = "host.trace.jsonl.authority.jsonl"
local bytes = import("core.base.bytes")
local maps = import("maps", {rootdir = os.scriptdir(), anonymous = true})
local ids = import("identity", {rootdir = path.join(os.scriptdir(),"../gameplay/session"), anonymous = true})

local function positive(n)
    return type(n) == "number" and n > 0 and n % 1 == 0 and n <= 9007199254740991
end

local function digest(value)
    return type(value) == "string" and #value == 64 and value:match("^[A-F0-9]+$")
end

local function read(file, label)
    assert(os.isfile(file.path) and not os.islink(file.path), "Missing " .. label)
    local text = io.readfile(file.path, {encoding = "binary"})
    assert(digest(file.sha) and hash.sha256(bytes(text)):upper() == file.sha and
           hash.sha256(file.path):upper() == file.sha, "Independent " .. label .. " file pin differs")
    return text
end

local function terminals(records)
    if type(records) ~= "table" or #records ~= 3 then return false end
    for i, name in ipairs({"Host", "A", "B"}) do
        local record = records[i]
        if type(record) ~= "table" or record.role ~= name or record.stop ~= "Clean" or
           record.exit ~= 0 or type(record.exitedAt) ~= "string" or record.exitedAt == "" then
            return false
        end
    end
    return true
end

local function finish(data, file, run, host, leg, first, final)
    assert(modes[leg] and (positive(run) or ids.wide(run)) and (positive(host) or ids.wide(host)) and positive(first) and positive(final) and
           final - first == 57, "Selected Host finish requires a reviewed identity and T+57 window")
    local text = read(file, "selected Host authority")
    assert(text:sub(-1) == "\n", "Selected trial closed journal ends in an incomplete row.")
    local commit, terminal, footer
    local count = 0
    for line in text:gmatch("([^\n]*)\n") do
        local row = data.decode(line, file.path)
        assert(data.is_object(row) and type(row.kind) == "string" and row.kind ~= "" and not footer,
               "Selected Host finish authority framing differs")
        if count == 0 then
            assert(row.kind == "authorityCapture" and row.schemaVersion == 1 and row.runId == run and
                   row.sessionId == run and row.process == host, "Selected Host finish authority header differs")
        elseif row.kind == "end" then
            footer = row
        else
            assert(row.kind ~= "authorityCapture" and row.sequence == count, "Selected Host authority sequence differs")
            if row.kind == "laneCommit" then
                assert(positive(row.tick), "Selected Host laneCommit tick is invalid")
                if row.tick == final then
                    assert(not commit and row.snapshotStatus == "observed" and data.is_object(row.snapshot)
                           and not maps.empty(row.snapshot), "Missing or repeated final observed snapshot")
                    commit = row
                end
            elseif row.kind == "gameplayTrialEnd" then
                assert(not terminal, "Selected Host finish is repeated")
                terminal = row
            end
        end
        count = count + 1
    end
    assert(terminal and terminal.leg == leg and terminal.result == "finished" and
           terminal.tick == final and terminal.finalTick == final, "Selected Host finish differs")
    assert(commit and commit.sequence < terminal.sequence, "Missing preceding same-tick laneCommit")
    assert(footer, "Selected Host finish authority footer unavailable")
    assert(footer.complete == true and footer.stopComplete == true and positive(footer.lastTick) and
           footer.lastTick >= final and footer.attempted == count - 2 and footer.written == count - 2 and
           footer.droppedRecords == 0 and footer.incompleteTicks == 0 and footer.workerTelemetryDrops == 0,
           "Selected Host finish authority footer is incomplete")
    return {
        Kind = terminal.kind, Run = run, Session = run, HostProcess = host, Mode = modes[leg], Leg = terminal.leg,
        Tick = terminal.tick, FinalTick = terminal.finalTick, Result = terminal.result,
        SourceSequence = terminal.sequence, LaneCommitSequence = commit.sequence, AuthorityClosed = true
    }
end

function closed(data, context, first, final)
    assert(maps.empty(context.active) and terminals(context.records),
           "Selected trial requires all three owned clean exits before causal finish readback.")
    local host = context.records[1]
    assert(host.authority == authority, "Selected trial closed authority leaf differs from the registered Host.")
    local file = {path = path.join(context.dir, authority)}
    file.sha = hash.sha256(file.path):upper()
    local leg = context.mode == modes.zero and "zero" or context.mode == modes.impaired and "impaired"
    return {Finish = finish(data, file, context.run, host.identity, leg, first, final),
            AuthoritySha256 = file.sha, AuthorityLog = host.authority}
end

function descriptor(data, files, reviewed)
    local leg = reviewed.Leg
    local mode = modes[leg]
    assert(mode, "Descriptor requires exactly one reviewed selected leg.")
    assert((positive(reviewed.Run) or ids.wide(reviewed.Run)) and
           (positive(reviewed.Host) or ids.wide(reviewed.Host)) and positive(reviewed.LauncherAnchor) and
           type(reviewed.RunId) == "string" and reviewed.RunId ~= "" and digest(reviewed.PlanSha256),
           "Missing reviewed selected run, plan or anchor.")
    local receipt = data.decode(read(files.receipt, "selected terminal receipt"), files.receipt.path)
    assert(receipt.run == reviewed.RunId and receipt.mode == mode and receipt.result == "pass" and
           receipt.exitCode == 0 and receipt.sessionId == reviewed.Run and
           receipt.evidenceLayer == "gameplay-trial-launcher-collection" and receipt.launcher == "launcher.json" and
           receipt.launcherSha256 == files.launcher.sha and receipt.materializedPlanSha256 == reviewed.PlanSha256,
           "Selected terminal receipt differs from the original reviewed launcher or run.")
    assert(path.filename(files.launcher.path) == "launcher.json", "Expected original launcher.json")
    local launcher = data.decode(read(files.launcher, "selected launcher"), files.launcher.path)
    assert(launcher.schemaVersion == 1 and launcher.mode == mode and launcher.runId == reviewed.RunId and
           launcher.sessionId == reviewed.Run and launcher.anchorTick == reviewed.LauncherAnchor and
           launcher.materializedPlanSha256 == reviewed.PlanSha256, "Selected launcher differs from reviewed run")
    local handoff = launcher.trialHandoff
    assert(data.is_object(handoff) and handoff.status == "host-bound" and handoff.mode == mode and
           handoff.run == reviewed.RunId, "Original launcher trialHandoff is unavailable or belongs to another leg")
    local projection = {}
    for _, field in ipairs({"NormalIdentitySetup", "DeadlinesMet", "TerminalComplete"}) do
        assert(handoff[field] == true, "Original launcher lacks true " .. field .. ".")
        projection[field] = true
    end
    assert(terminals(launcher.processes), "Original launcher lacks the selected role terminals.")
    local host = launcher.processes[1]
    assert(host.identity == reviewed.Host and host.authority == authority and handoff.authorityLog == authority and
           path.filename(files.authority.path) == authority and handoff.authoritySha256 == files.authority.sha,
           "Original Host capture reference differs from the separate closed Host descriptor.")
    local observed = handoff.observedFinish
    assert(data.is_object(observed) and observed.AuthorityClosed == true, "Expected a closed authority journal")
    local original = finish(data, files.authority, reviewed.Run, reviewed.Host, leg,
                            reviewed.LauncherAnchor + 812, reviewed.LauncherAnchor + 869)
    for field, value in pairs(original) do
        assert(observed[field] == value, "Selected finish differs in " .. field)
    end
    projection.observedFinish = observed
    projection.Baselines = handoff.Baselines
    for _, role in ipairs({"A", "B"}) do
        local baseline = handoff.Baselines and handoff.Baselines[role]
        assert(data.is_object(baseline) and data.is_object(baseline.Record) and data.is_object(baseline.Phase) and
               data.is_object(baseline.Header), "Original launcher lacks the " .. role .. " baseline projection.")
    end
    return projection
end
