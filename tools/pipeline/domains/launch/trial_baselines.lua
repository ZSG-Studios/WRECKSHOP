-- Bind each original stdout observation to its recorded phase, capture and Host state.
local json = import("core.base.json", {anonymous = true})
local maps = import("maps", {rootdir = os.scriptdir(), anonymous = true})
local ids = import("identity", {rootdir = path.join(os.scriptdir(),"../gameplay/session"), anonymous = true})

local function capture_id(n)
    return ids.wide(n) or (type(n) == "number" and n > 0 and n % 1 == 0 and n <= 9007199254740991)
end

local function unique(rows, predicate, message)
    local found
    for _, row in ipairs(rows) do
        if predicate(row) then
            assert(not found, message)
            found = row
        end
    end
    assert(found, message)
    return found
end

local function positive(n)
    return type(n) == "number" and n > 0 and n % 1 == 0
end

local function observation(contents)
    local result
    local index = 0
    for line in (contents .. "\n"):gmatch("([^\n]*)\n") do
        index = index + 1
        line = line:gsub("\r$", "")
        if line:match("^client_observation ") and line:match(" baseline=true$") then
            local epoch, tick, body, x, y, z, owner, revision, contacts = line:match(
                "^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+) " ..
                "position_mm=%[(%-?%d+), (%-?%d+), (%-?%d+)%] owner=(%S+) revision=(%d+) contacts=(%d+) baseline=true$")
            assert(not result and epoch, "Expected a single well-formed client baseline")
            assert(owner == "None" or owner:match("^Some%(%d+%)$"), "Unexpected baseline owner")
            result = {line = index, epoch = tonumber(epoch), tick = tonumber(tick), body = tonumber(body),
                      position = {tonumber(x), tonumber(y), tonumber(z)},
                      owner = owner == "None" and json.purenull or tonumber(owner:match("%d+")),
                      revision = tonumber(revision), contacts = tonumber(contacts)}
        end
    end
    assert(result, "Missing client baseline")
    return result
end

local function original(context, leaf, pins)
    local file = path.join(context.dir,leaf)
    if pins then
        assert(os.isfile(file) and not os.islink(file),"Missing original selected baseline " .. leaf)
    end
    local raw = io.readfile(file,{encoding="binary"})
    if pins then
        local bytes = import("core.base.bytes")
        assert(hash.sha256(bytes(raw)):upper() == pins[leaf],"Changed original selected baseline " .. leaf)
    end
    return raw
end

function resolve(data, context, pins)
    assert((context.mode == "GameplayZero" or context.mode == "GameplayImpaired") and maps.empty(context.active),
           "Selected baselines require a closed gameplay trial.")
    local proof = {}
    for _, role in ipairs({"A", "B"}) do
        local stem = "client-" .. role:lower()
        local signal = "supplemental-" .. role:lower() .. "-baseline"
        local missing = "Selected baseline requires one original role and phase for " .. role .. "."
        local record = unique(context.records, function(r) return r.role == role end, missing)
        local phase = unique(context.phases, function(p) return p.signal == signal end, missing)
        assert(capture_id(context.identity) and capture_id(record.identity) and
               positive(record.baselineEpoch) and positive(phase.tick) and
               positive(phase.line) and record.attempt == 1 and record.log == stem .. ".log" and
               record.trace == stem .. ".trace.jsonl" and record.stop == "Clean" and phase.role == role and
               phase.attempt == record.attempt and phase.process == record.identity and phase.log == record.log and
               phase.epoch == record.baselineEpoch, "Selected baseline registration differs for " .. role .. ".")
        local header = data.decode(original(context,record.trace,pins):match("^([^\n]+)"), record.trace)
        assert(header.kind == "capture" and header.schemaVersion == 1 and header.role == "client" and
               header.runId == context.identity and header.sessionId == context.identity and header.process == record.identity,
               "Selected baseline capture identity differs for " .. role .. ".")
        local stdout = observation(original(context,record.log,pins))
        assert(stdout.line == phase.line and stdout.epoch == phase.epoch and stdout.tick == phase.tick,
               "Selected baseline differs from the original stdout for " .. role .. ".")
        proof[role] = {Record = record, Phase = phase, Header = header}
    end
    return proof
end

local function fields(source, expected, label)
    for key, value in pairs(expected) do assert(source[key] == value, label .. " " .. key) end
end

function compare(proof, bundle, body)
    for _, role in ipairs({"A", "B"}) do
        local client, log = bundle.clients[role], bundle.logs[role]
        local observed = observation(client.stdout)
        local admission = unique(bundle.rows, function(row)
            return row.kind == "admittedPeer" and row.epoch == client.epoch
        end, role .. " missing or duplicate admission")
        fields(admission, {epoch = client.epoch, player = client.player, peer = client.peer}, role .. " admission")
        assert(positive(admission.tick) and admission.tick < bundle.anchor - 4, role .. " admission tick")
        fields(proof[role].Record, {role = role, attempt = 1, identity = client.process, log = log,
                                    baselineEpoch = client.epoch}, role .. " registration")
        fields(proof[role].Header, {kind = "capture", schemaVersion = 1, role = "client", runId = client.run,
                                    sessionId = client.session, process = client.process}, role .. " checkpoint")
        fields(proof[role].Phase, {role = role, attempt = 1, process = client.process, log = log, line = observed.line,
                                   signal = "supplemental-" .. role:lower() .. "-baseline", tick = observed.tick,
                                   epoch = client.epoch}, role .. " phase")
        local offset = role == "A" and 20 or 784
        local owner = role == "B" and bundle.clients.A.player or json.purenull
        assert(observed.epoch == client.epoch and observed.body == body and observed.tick >= admission.tick and
               observed.tick <= bundle.anchor - 812 + offset and observed.contacts == 0 and observed.owner == owner and
               observed.position[1] == -100 and observed.position[2] == 0 and observed.position[3] == 0,
               role .. " selected baseline")
        local publication = unique(bundle.rows, function(row)
            return row.kind == "publishState" and row.peer == client.peer and row.epoch == observed.epoch and
                   row.tick == observed.tick
        end, role .. " baseline publication count")
        fields(publication.state, {bodyId = body, owner = owner, revision = observed.revision,
                                   contacts = observed.contacts}, role .. " baseline state")
        assert(positive(admission.sequence) and positive(publication.sequence) and admission.sequence < publication.sequence,
               role .. " baseline sequence")
        local position = publication.state.positionMm
        assert(#position == 3, role .. " baseline position")
        for i = 1, 3 do assert(position[i] == observed.position[i], role .. " baseline position") end
    end
end
