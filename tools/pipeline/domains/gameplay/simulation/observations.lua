-- Normalize the independent authority, client-attempt and worker streams.
-- A disagreement in body state must reach the comparator unchanged.
local attempts = {A = "A:1", B = "B:1", BClean = "B:2", BCrash = "B:3"}

local function envelope(trace, manifest, process, role, data)
    if not data.is_object(trace) or trace.runId ~= manifest.runId or trace.sessionId ~= manifest.sessionId or
       trace.process ~= process or not data.is_array(trace.rows) then
        return "Missing or mismatched " .. role .. " trace"
    end
    if trace.schemaVersion ~= 1 or trace.droppedRecords ~= 0 then
        return "Unsupported schema or dropped records in " .. role .. " trace"
    end
end

local function snapshot(row, trace, body, data, common)
    if not data.is_object(row) or row.bodyId ~= body or not data.is_array(row.positionMm) or
       #row.positionMm ~= 3 or not data.is_array(row.cueIds) or
       (row.owner ~= "none" and row.owner ~= "A" and row.owner ~= "B") then
        return nil, "Invalid observation snapshot or missing cueIds"
    end
    assert(common.opaque(row.sample), "invalid snapshot sample")
    for _, key in ipairs({"runId", "sessionId", "process"}) do
        if row[key] ~= nil and row[key] ~= trace[key] then return nil, "Observation row provenance mismatch" end
    end
    for _, key in ipairs({"tick", "revision", "contacts"}) do
        assert(common.integer(row[key], 0), "invalid snapshot " .. key)
    end
    for _, axis in ipairs(row.positionMm) do assert(common.integer(axis, -9223372036854775808), "invalid coordinate") end
    for _, cue in ipairs(row.cueIds) do assert(common.opaque(cue), "invalid cue") end
    return {runId = trace.runId, sessionId = trace.sessionId, process = trace.process, sample = row.sample,
            tick = row.tick, bodyId = row.bodyId, positionMm = row.positionMm, owner = row.owner,
            revision = row.revision, contacts = row.contacts, cueIds = row.cueIds}
end

local function identities(manifest, data, common)
    assert(data.is_object(manifest.processes) and data.is_object(manifest.workers), "missing manifest identities")
    local names, roles, workers = {}, 0, 0
    for role, id in pairs(manifest.processes) do
        assert((role == "authority" or attempts[role]) and common.opaque(id), "invalid manifest role")
        if names[id] then return "Duplicate manifest process identity" end
        names[id], roles = true, roles + 1
    end
    for index, id in pairs(manifest.workers) do
        assert(index:match("^[1-9]%d*$") and common.opaque(id), "invalid worker identity")
        if names[id] then return "Duplicate manifest process identity" end
        names[id], workers = true, workers + 1
    end
    assert(roles == 5 and workers > 0, "incomplete manifest process inventory")
end

local function worker_rows(input, ticks, data, common)
    local manifest = input.manifest
    local processes, pending, joined = {}, {}, data.array()
    for _, trace in ipairs(input.workers) do
        assert(common.integer(trace.incarnation, 1), "invalid worker incarnation")
        local index = string.format("%d", trace.incarnation)
        assert(manifest.workers[index] and not processes[index], "unexpected or duplicate worker trace")
        processes[index] = true
        local error = envelope(trace, manifest, manifest.workers[index], "worker", data)
        if error then return nil, error end
        assert(#trace.rows > 0, "missing worker request observations")
        for _, row in ipairs(trace.rows) do
            assert(common.opaque(row.requestId) and common.opaque(row.outcome) and
                   common.integer(row.requestTick, 0), "invalid worker observation")
            local key = index .. "/" .. row.requestId
            assert(not pending[key], "duplicate worker observation")
            pending[key] = {row = row, process = trace.process}
        end
    end
    for index in pairs(manifest.workers) do
        if not processes[index] then return nil, "Missing declared worker trace" end
    end
    for _, link in ipairs(input.host.workerLinks) do
        assert(common.opaque(link.sample) and common.opaque(link.requestId) and common.integer(link.tick, 0)
               and common.integer(link.requestTick, 0) and common.integer(link.incarnation, 1), "invalid worker link")
        local key = string.format("%d/%s", link.incarnation, link.requestId)
        local evidence = pending[key]
        if ticks[link.sample] ~= link.tick or not evidence or evidence.row.requestTick ~= link.requestTick then
            return nil, "Missing or mismatched worker correlation"
        end
        table.insert(joined, {sample = link.sample, tick = link.tick, requestId = link.requestId,
            requestTick = evidence.row.requestTick, incarnation = link.incarnation,
            process = evidence.process, outcome = evidence.row.outcome})
        pending[key] = nil
    end
    for _ in pairs(pending) do raise("unmatched worker observation") end
    return joined
end

function normalize(input, data, common)
    local manifest, expected, host = input.manifest, input.expected, input.host
    assert(manifest.schemaVersion == 1 and expected.schemaVersion == 1 and manifest.scope == "windows-live" and
           expected.scope == manifest.scope and data.is_array(expected.samples) and #expected.samples > 0,
           "unsupported observation scope or inventory")
    for _, key in ipairs({"runId", "sessionId", "bodyId"}) do assert(common.opaque(manifest[key]), "invalid " .. key) end
    local error = identities(manifest, data, common) or envelope(host, manifest, manifest.processes.authority, "authority", data)
    if error then return nil, error end
    assert(#host.rows == #expected.samples and data.is_array(host.workerLinks) and #host.workerLinks > 0,
           "authority sample count or worker links differ")
    local authority, recipients = data.array(), data.array()
    local ticks, wanted, roles = {}, {}, {}
    for i, sample in ipairs(expected.samples) do
        local row, reason = snapshot(host.rows[i], host, manifest.bodyId, data, common)
        if not row then return nil, reason end
        assert(row.sample == sample.id and not ticks[row.sample], "authority sample order differs")
        ticks[row.sample], authority[i] = row.tick, row
        for _, target in ipairs(sample.to) do
            local key = row.sample .. "/" .. target
            assert((target == "A:1" or target:match("^B:[123]$")) and not wanted[key], "invalid recipient inventory")
            wanted[key] = true
        end
    end
    for _, trace in ipairs(input.clients) do
        local role = trace.role
        assert(attempts[role] and not roles[role], "missing or duplicate client trace role")
        roles[role] = true
        local mismatch = envelope(trace, manifest, manifest.processes[role], "client", data)
        if mismatch then return nil, mismatch end
        for _, value in ipairs(trace.rows) do
            local row, reason = snapshot(value, trace, manifest.bodyId, data, common)
            if not row then return nil, reason end
            assert(common.opaque(value.process) and common.integer(value.epoch, 1), "invalid recipient coordinates")
            local recipient = string.format("%s:%d", value.recipient, value.epoch)
            local key = row.sample .. "/" .. recipient
            if recipient ~= attempts[role] or value.process ~= trace.process or not wanted[key] then
                return nil, "Unexpected or duplicate recipient sample"
            end
            if row.tick ~= ticks[row.sample] then return nil, "Confirmed tick mismatch" end
            row.recipient, row.epoch, wanted[key] = value.recipient, value.epoch, nil
            table.insert(recipients, row)
        end
    end
    for role in pairs(attempts) do
        if not roles[role] then return nil, "Missing frozen recipient samples or client traces" end
    end
    for _ in pairs(wanted) do return nil, "Missing frozen recipient samples or client traces" end
    local workers, reason = worker_rows(input, ticks, data, common)
    if not workers then return nil, reason end
    return {schemaVersion = 1, scope = manifest.scope, runId = manifest.runId, sessionId = manifest.sessionId,
        bodyId = manifest.bodyId, processes = manifest.processes, droppedRecords = host.droppedRecords,
        authority = authority, recipients = recipients, worker = workers}
end

local function mutate(input, change)
    local parent = input
    for i = 1, #change.path - 1 do parent = parent[change.path[i]] end
    local key = change.path[#change.path]
    assert(parent[key] ~= nil, "missing observation mutation target")
    if change.action == "set" then
        assert(change.value ~= nil and change.value ~= parent[key], "unchanged mutation")
        parent[key] = change.value
    elseif change.action == "remove" then
        if type(key) == "number" then table.remove(parent, key) else parent[key] = nil end
    elseif change.action == "duplicate" then
        table.insert(parent, parent[key])
    else
        raise("unknown observation mutation")
    end
end

function exercise(ctx, spec, work, data, common, root)
    assert(spec.fixture == "observations.json", "unknown observation fixture")
    local file = path.join(root, "observations.json")
    local pin = common.digest(file)
    local input = data.read(file)
    if spec.mutation then
        assert(normalize(input, data, common), "invalid unmodified observation inputs")
        mutate(input, spec.mutation)
    end
    local result, reason = normalize(input, data, common)
    assert(pin == common.digest(file), "observation inputs changed")
    if spec.refusal then
        assert(not result and reason == spec.refusal, "unexpected observation refusal " .. tostring(reason))
        return {fixtureSha256 = pin, refusal = reason}
    end
    assert(result and spec.expected, "observation join failed " .. tostring(reason))
    local expected = spec.expected
    if spec.id == "preserve-recipient-disagreement" then
        assert(result.recipients[expected.recipient].positionMm[1] == expected.recipientX and
               result.authority[expected.authority].positionMm[1] == expected.authorityX, "observation disagreement lost")
    else
        assert(spec.id == "matched-process-attempts" and result.droppedRecords == expected.droppedRecords,
               "missing observation outcome")
        for group, count in pairs(expected.counts) do assert(#result[group] == count, "incorrect " .. group .. " count") end
        for _, row in ipairs(result.authority) do
            assert(row.process == expected.authorityProcess and row.runId == expected.runId and
                   row.sessionId == expected.sessionId, "authority provenance differs")
        end
        for i, row in ipairs(result.recipients) do
            assert(row.runId == expected.runId and row.sessionId == expected.sessionId, "recipient provenance differs")
            common.compare(data, {row.process, row.epoch, row.sample, row.tick}, expected.recipients[i], "recipient")
        end
        for i, row in ipairs(result.worker) do
            assert(row[expected.absentWorkerField] == nil, "worker-private label leaked")
            common.compare(data, {row.process, row.incarnation, row.requestId, row.requestTick}, expected.workers[i], "worker")
        end
        assert(result.recipients[1].cueIds[1] == expected.firstCue and #result.recipients[4].cueIds == expected.firstBCues,
               "recipient cue projection differs")
    end
    return {fixtureSha256 = pin, capture = result}
end
