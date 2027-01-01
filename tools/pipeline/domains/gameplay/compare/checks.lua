local json = import("core.base.json", {anonymous = true})
-- Lanes are a synthetic recording. Checkpoints are independently authored acceptance data.
local function number(n)
    return type(n) == "number" and n % 1 == 0 and math.abs(n) <= 9007199254740991
end

local function opaque(s)
    return type(s) == "string" and #s <= 128 and s:match("^[%w][%w._%-]*$") ~= nil
end

local function has(list, value)
    for _, item in ipairs(list or {}) do if item == value then return true end end
    return false
end

local function snapshot(row, id, label)
    if type(row) ~= "table" or row.bodyId ~= id then return label .. " body identity mismatch" end
    for _, k in ipairs({"tick", "revision", "contacts"}) do
        if not number(row[k]) or row[k] < 0 then return label .. " invalid " .. k end
    end
    if not has({"A", "B", "none"}, row.owner) then return label .. " invalid owner" end
    if type(row.positionMm) ~= "table" or #row.positionMm ~= 3 then return label .. " invalid positionMm" end
    for _, n in ipairs(row.positionMm) do if not number(n) then return label .. " invalid positionMm coordinate" end end
    if type(row.cueIds) ~= "table" or (#row.cueIds == 0 and not json.is_marked_as_array(row.cueIds)) then return label .. " missing cueIds array" end
    for _, cue in ipairs(row.cueIds) do if not opaque(cue) then return label .. " cue must be an opaque ID" end end
end

local roles = {["A:1"]="A", ["B:1"]="B", ["B:2"]="BClean", ["B:3"]="BCrash"}
local rejected = {"repeated-input", "expired-generation", "bad-second-command", "bad-worker-reply", "worker-interrupted"}

-- Scope is a recorded trace property, never a claim about the machine running this comparison.
function compare(trace, expected)
    if trace.schemaVersion ~= 1 or trace.scope ~= "windows-live" then return "Wrong trace schema or scope" end
    for _, field in ipairs({"runId", "sessionId", "bodyId"}) do
        if not opaque(trace[field]) then return field .. " must be an opaque ID" end
    end
    if trace.droppedRecords ~= 0 then return "Missing or dropped trace records" end
    local used, samples, rows, cues = {}, {}, {}, {}
    for _, role in ipairs({"authority", "A", "B", "BClean", "BCrash"}) do
        local id = trace.processes[role]
        if not opaque(id) then return "Process " .. role .. " must be an opaque ID" end
        if used[id] then return "Process identities must be distinct" end
        used[id] = true
    end
    for _, sample in ipairs(expected) do samples[sample.Id] = sample end
    for _, row in ipairs(trace.recipients) do
        if not opaque(row.sample) or not has({"A","B"}, row.recipient) or not number(row.epoch) or row.epoch < 1 then
            return "Invalid recipient identity"
        end
        local role = row.recipient .. ":" .. string.format("%.0f", row.epoch)
        local key = row.sample .. "/" .. role
        if not samples[row.sample] or not has(samples[row.sample].To, role) then return "Unexpected recipient " .. key end
        if rows[key] then return "Duplicate recipient " .. key end
        rows[key] = row
    end
    if #trace.authority ~= #expected then return "Missing or extra authority samples" end
    local prev
    for i, sample in ipairs(expected) do
        local h, id = trace.authority[i], sample.Id
        local err = snapshot(h, trace.bodyId, id .. " authority")
        if err then return err end
        if h.runId ~= trace.runId or h.sessionId ~= trace.sessionId or h.process ~= trace.processes.authority then
            return id .. " authority provenance mismatch"
        end
        if h.sample ~= id or h.owner ~= sample.Owner then return id .. " authority sample or owner mismatch" end
        if h.positionMm[1] ~= sample.Xmm or h.positionMm[2] ~= 0 or h.positionMm[3] ~= 0 then
            return id .. " authority position differs from the authored lane"
        end
        if #h.cueIds ~= sample.Begins then return id .. " unexpected authority contact cues" end
        for _, cue in ipairs(h.cueIds) do
            if cues[cue] then return id .. " duplicate authority cue " .. cue end
            cues[cue] = true
        end
        if prev then
            if h.tick <= prev.tick or h.revision < prev.revision or h.contacts - prev.contacts ~= sample.Begins then
                return id .. " authority tick, revision or contact progression mismatch"
            end
            local dx = h.positionMm[1] - prev.positionMm[1]
            if dx ~= 0 and h.revision == prev.revision then return id .. " changed position without revising the body" end
            if (sample.Motion == "still" and dx ~= 0) or (sample.Motion == "move" and dx == 0)
                or (sample.Motion == "right" and dx <= 0) then return id .. " authority X-lane motion mismatch" end
            if has(rejected, id) and h.revision ~= prev.revision then return id .. " rejected request changed the body revision" end
        elseif h.contacts ~= 0 then return id .. " baseline contact count must be zero" end
        for _, destination in ipairs(sample.To) do
            local key = id .. "/" .. destination
            local r = rows[key]
            if not r then return "Missing recipient " .. key end
            err = snapshot(r, trace.bodyId, key)
            if err then return err end
            if r.runId ~= trace.runId or r.sessionId ~= trace.sessionId then return key .. " recipient provenance mismatch" end
            if r.tick ~= h.tick or r.process ~= trace.processes[roles[destination]] then return key .. " confirmed tick or process mismatch" end
            local x = has(sample.HidePosition, r.recipient) and 0 or sample.Xmm
            local hidden = has(sample.HideContact, r.recipient)
            if r.positionMm[1] ~= x or r.positionMm[2] ~= 0 or r.positionMm[3] ~= 0 or r.owner ~= h.owner
                or r.revision ~= h.revision or r.contacts ~= (hidden and 0 or h.contacts) then return key .. " confirmed state mismatch" end
            local delivered = (hidden or has(sample.Baseline, r.recipient)) and {} or h.cueIds
            if table.concat(r.cueIds, ",") ~= table.concat(delivered, ",") then return key .. " cue mismatch" end
        end
        prev = h
    end
    return "pass"
end

local function recording(lanes)
    local t = {schemaVersion=1, scope="windows-live", runId="example-run", sessionId="example-session",
               bodyId="lane-body", droppedRecords=0, authority={}, recipients={},
               processes={authority="p-host",A="p-a",B="p-b",BClean="p-b-clean",BCrash="p-b-fresh"}}
    local rev, prior = 9
    for i, lane in ipairs(lanes) do
        local id, x = lane[1], tonumber(lane[2])
        if prior and x ~= prior then rev = rev + 1 end
        prior = x
        local function observation(role)
            return {sample=id, tick=29+i, bodyId=t.bodyId, runId=t.runId, sessionId=t.sessionId,
                    process=t.processes[role], positionMm={x,0,0}, owner=lane[3], revision=rev,
                    contacts=tonumber(lane[4]), cueIds=lane[5] == "-" and json.mark_as_array({}) or {lane[5]}}
        end
        table.insert(t.authority, observation("authority"))
        for dest in lane[6]:gmatch("[^,]+") do
            local r = observation(roles[dest])
            r.recipient, r.epoch = dest:sub(1,1), tonumber(dest:sub(3))
            if dest == "B:1" and id == "position-hidden" then r.positionMm = {0,0,0} end
            if dest == "B:1" and id == "contact-hidden" then r.contacts, r.cueIds = 0, json.mark_as_array({}) end
            table.insert(t.recipients, r)
        end
    end
    return t
end

local function change(t, c)
    local op = c[1]
    if op == "unchanged" then return end
    if op == "header" or op == "delete" then t[c[2]] = c[3]; return end
    if op == "alias" then t.processes[c[2]] = t.processes[c[3]]; return end
    local affected = 0
    for _, set in ipairs({t.authority, t.recipients}) do
        for i = #set, 1, -1 do
            local r = set[i]
            if r.sample == c[2] and (c[3] == "all" or c[3] == (r.recipient or "authority")) then
                if op == "remove" then table.remove(set, i)
                elseif op == "duplicate" then table.insert(set, r)
                elseif op == "increment" then r[c[4]] = r[c[4]] + 1
                elseif op == "set" then r[c[4]] = c[5]
                else raise("unknown recording edit") end
                affected = affected + 1
            end
        end
    end
    assert(affected > 0, "recording mutation missed its subject")
end

function check(ctx, row, spec, work)
    if spec.native_source then
        -- A control that reads files, not a recording edit.
        local source = path.join(ctx.root, spec.native_source)
        return import(path.basename(source), {rootdir = path.directory(source), anonymous = true}).run(ctx, work)
    end
    local dir = path.join(ctx.root, "tools/pipeline/domains/gameplay/compare")
    local t = recording(json.loadfile(path.join(dir, "lanes.json")))
    local oracle = json.loadfile(path.join(dir, "checkpoints.json"))
    assert(#t.authority == 25 and #t.recipients == 44 and #oracle == 25 and spec.authority == 25 and spec.recipients == 44)
    assert(compare(t, oracle) == "pass", "positive control failed")
    change(t, spec.change)
    local observed = compare(t, oracle)
    assert((spec.change[1] == "unchanged") == (spec.expect == "pass") and observed == spec.expect,
           "expected " .. spec.expect .. ", observed " .. observed)
    return true
end
