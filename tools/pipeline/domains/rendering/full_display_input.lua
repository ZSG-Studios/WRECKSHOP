-- The input of `live-rendering-review full-display` (display/public.rs), built
-- from a closed Full run after live-normalize has validated its originals.
-- Every value comes from a read original. A missing one refuses by name.
-- The reviewer still pins the published file and supplies that digest.

local function need(value, what)
    assert(value ~= nil, "Full display input is missing " .. what)
    return value
end

local function unchanged(s)
    local files = {}
    for file in pairs(need(s.files, "the source pins")) do table.insert(files, file) end
    table.sort(files)
    for _, file in ipairs(files) do
        assert(os.isfile(file) and not os.islink(file) and hash.sha256(file):upper() == s.files[file],
            "Full display input source changed: " .. path.filename(file))
    end
end

-- The analyzer reads client body and owner as the original decimal text.
local function sample(s, identity, seen, what)
    local null = s.data.decode("null")
    local owner = need(seen.owner, what .. " owner")
    local out = {line = need(seen.line, what .. " line"), tick = need(seen.tick, what .. " tick"),
        epoch = need(seen.epoch, what .. " epoch"), baseline = need(seen.baseline, what .. " baseline flag"),
        bodyId = identity.decimal(need(seen.bodyId, what .. " body")),
        positionMm = s.data.array(need(seen.positionMm, what .. " position")),
        revision = need(seen.revision, what .. " revision"), contacts = need(seen.contacts, what .. " contacts")}
    if owner == null then out.owner = null else out.owner = identity.decimal(owner) end
    return out
end

local function recipient(s, src, identity, role)
    local record, client = s.records[role], need(s.clients[role], role .. " observations")
    local capture = need(s.captures[role], role .. " capture")
    assert(#capture >= 2, "Full display input is missing the " .. role .. " capture header or footer")
    local header = s.data.decode(capture[1], role .. " capture header")
    src.header(header, s.launcher.sessionId, record.identity, "client")
    local footer = s.data.decode(capture[#capture], role .. " capture footer")
    assert(footer.kind == "end" and footer.droppedRecords == 0,
        "Full display input has an open or lossy " .. role .. " capture")
    local snapshots, count = {}, 0
    for tick, seen in pairs(need(client.snapshots, role .. " snapshots")) do
        snapshots[string.format("%.0f", tick)] = sample(s, identity, seen, role .. " snapshot")
        count = count + 1
    end
    assert(count > 0, "Full display input is missing " .. role .. " snapshots")
    -- The analyzer needs an array for both roles, also when B received none.
    local cues = s.data.array()
    for i, cue in ipairs(need(client.cues, role .. " cues")) do
        cues[i] = {id = identity.decimal(need(cue.id, role .. " cue identifier")),
            tick = need(cue.tick, role .. " cue tick"),
            deliveredThrough = need(cue.deliveredThrough, role .. " cue watermark")}
    end
    return {Header = header, Process = record.identity, Log = need(record.log, role .. " log name"),
        RunId = s.launcher.sessionId, SessionId = s.launcher.sessionId, Complete = true,
        Dropped = footer.droppedRecords,
        Observations = {baseline = sample(s, identity, need(client.baseline, role .. " baseline"), role .. " baseline"),
            snapshots = snapshots, cues = cues}}
end

-- s is live-normalize's validated state. completions is the second result of
-- session.workers.join. review names the independently pinned review file.
local function build(s, src, identity, completions, review)
    for _, key in ipairs({"Launcher", "Receipt", "Plan"}) do
        need(s.paths[key], key .. " path")
        need(s.pins[key], key .. " digest")
    end
    unchanged(s)
    assert(type(review.path) == "string" and type(review.sha256) == "string",
        "Full display input is missing the independent review file or its digest")
    assert(os.isfile(review.path) and hash.sha256(review.path):upper() == review.sha256:upper(),
        "Full display input review differs from its pinned digest")
    local raw = src.read(review.path, review.sha256:upper())
    local envelope = s.data.decode(raw, "independent Full viewer review")
    local reviewed = need(envelope.Plan, "the reviewed plan")
    local bytes = src.read(s.paths.Plan, s.pins.Plan)
    assert(reviewed.PlanSha256 == s.pins.Plan, "Full display input review names another plan")
    local octets = s.data.array()
    for i = 1, #bytes do octets[i] = bytes:byte(i) end
    local plan = {PlanBytes = octets, PlanSha256 = s.pins.Plan,
        OriginalPlan = need(reviewed.OriginalPlan, "the reviewed original plan"),
        Application = need(envelope.Application, "the reviewed application")}
    if s.plan.D29Exercise ~= nil then
        plan.ControlExercise = need(reviewed.ControlExercise, "the reviewed control exercise")
    end

    local journal = need(s.journal, "the authority journal")
    local rows = s.data.array()
    for i, row in ipairs(need(journal.rows, "the authority rows")) do rows[i] = row end
    assert(#rows > 0, "Full display input is missing the authority rows")

    local records, recipients = {}, {}
    for _, role in ipairs({"Host", "A", "B"}) do records[role] = need(s.records[role], role .. " process record") end
    for _, role in ipairs({"A", "B"}) do recipients[role] = recipient(s, src, identity, role) end

    assert(completions and #completions > 0, "Full display input is missing validated worker completions")
    local joins = s.data.array()
    for i, join in ipairs(completions) do
        for _, key in ipairs({"hostProcess", "workerProcess", "exchange", "completion", "workerReplyValues",
                              "validatedWorkerReply"}) do
            need(join[key], "worker completion " .. key)
        end
        joins[i] = join
    end

    return {Launcher = s.launcher, Receipt = s.receipt, Plan = s.plan, Review = plan,
        Journal = {Header = need(journal.header, "the authority header"), Rows = rows,
            Footer = need(journal.footer, "the authority footer")},
        Records = records, Recipients = recipients, Completions = joins}
end

-- Writes a new file and returns the path and digest a reviewer has to confirm.
local function write(s, src, identity, completions, review, destination)
    s.data.write(destination, build(s, src, identity, completions, review))
    return {path = destination, sha256 = hash.sha256(destination):upper()}
end

-- For the launch record: names the file, never a path, publishes only this
-- producer's own reasons and never raises.
function record(s, src, identity, completions, review, destination)
    local result
    try {
        function ()
            local written = write(s, src, identity, completions, review, destination)
            result = {file = path.filename(destination), sha256 = written.sha256}
        end,
        catch { function (err)
            result = {error = tostring(err):match("Full display input[^\r\n]*") or "Full display input unavailable"}
        end }
    }
    return result
end
