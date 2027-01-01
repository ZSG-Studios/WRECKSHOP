-- Active-turn bridge. MAIN persists the returned ledger in the existing
-- schedule BEFORE sending any Ready envelope. Issue evidence uses read-only
-- access to the four canonical files. No app, clock or writer access.
local function text(value)
    return type(value) == "string" and value ~= "" and not value:find("%c")
        and not value:find("^%s") and not value:find("%s$")
end

-- The record is a repository-relative text file with an optional section
-- anchor. MAIN verifies the assigned file before publishing the handoff.
local function locator(value)
    if not text(value) then return end
    local file, anchor = value:match("^([^#]+)#([A-Za-z0-9_%-]+)$")
    if not file then file = value end
    if not file:find("/", 1, true) or file:find("[^A-Za-z0-9_./%-]") or file:find("^/") or file:find("//") then return end
    for component in file:gmatch("[^/]+") do
        if component == "." or component:sub(-1) == "." then return end
    end
    local extension = file:match("%.([a-z]+)$")
    if extension ~= "md" and extension ~= "json" and extension ~= "txt" then return end
    return file, anchor
end

local function active_item(item)
    local event = item.Events[#item.Events]
    return not event or event.State == "SENT" or event.State == "WORKING"
end

local function reserve_active(api, w, ids, writers, owners)
    local id, thread, owner = w.Id:lower(), w.Thread:lower(), w.Owner:lower()
    if ids[id] or (owners[thread] and owners[thread] ~= owner) then return false end
    ids[id], owners[thread] = true, owner
    for file in pairs(api.file_set(w.WritePaths)) do
        if writers[file] then return false end
        writers[file] = true
    end
    return true
end

local issue_dir = "markdowns/issues/"
local issue_phases = {repair=true, review=true, verification=true}

local function issue_id(value)
    return type(value) == "string" and value:match("^WS%-%d%d%d$")
end

local function issue_start(api, binding)
    if not api.is_object(binding) or not issue_id(binding.Id) or not issue_phases[binding.Phase]
        or not api.is_object(binding.Start) or not text(binding.Start.baseline) then return end
    local id, phase, length, revision = binding.Start.baseline:match("^v1:(WS%-%d+):([a-z]+):(%d+):([0-9A-F]+)$")
    local size = tonumber(length)
    if id ~= binding.Id or phase ~= binding.Phase or not api.is_pin(revision) or not api.is_int(size)
        or tostring(size) ~= length or binding.Start.path ~= issue_dir .. id .. "/" .. phase .. ".md" then return end
    return size, revision
end

function issue_assignment(id, record)
    local file = locator(record)
    local from_record, name
    if file then from_record, name = file:match("^markdowns/issues/(WS%-%d%d%d)/([^/]+)$") end
    local invalid = type(record) == "string" and record:lower():find("^markdowns/issues/ws%-")
        and (not from_record or (name ~= "README.md" and not issue_phases[(name or ""):match("^([a-z]+)%.md$")]))
    local canonical = id:upper()
    if issue_id(canonical) then return canonical, invalid or (from_record and from_record ~= canonical) end
    return from_record, invalid
end

-- The approved worker supplies the issue-finish result. Replay validates its
-- binding without consulting newer files or changing accepted history.
local function completion_records(api, work, event)
    if work.CompletionCheck ~= true or not api.is_array(event.Findings) then return end
    local result, seen = {}, {}
    local function add(update)
        if not issue_start(api, update) or seen[update.Id] or not api.is_pin(update.FinishPin)
            or not api.is_object(update.Finish) or update.Finish.path ~= update.Start.path
            or not api.is_pin(update.Finish.revision)
            or api.fingerprint({path=update.Finish.path, revision=update.Finish.revision}) ~= update.FinishPin then return false end
        for field in pairs(update.Finish) do if field ~= "path" and field ~= "revision" then return false end end
        seen[update.Id] = true
        table.insert(result, update)
        return true
    end
    if work.Issue then
        if not add(event.Issue) or event.Issue.Id ~= work.Issue.Id or event.Issue.Phase ~= work.Issue.Phase
            or event.Issue.Start.baseline ~= work.Issue.Start.baseline then return end
    elseif event.Issue ~= nil then return end
    for _, finding in ipairs(event.Findings) do if not add(finding) then return end end
    return result
end

local function read_issue_page(root, id, name)
    local dir = root
    for _, component in ipairs({"markdowns", "issues", id}) do
        dir = path.join(dir, component)
        if not os.isdir(dir) or os.islink(dir) then return end
    end
    local file = path.join(dir, name)
    if not os.isfile(file) or os.islink(file) then return end
    local body
    try {
        function () body = io.readfile(file, {encoding="binary"}) end,
        catch { function () body = nil end }
    }
    return body
end

local phase_metadata = {"**Stage**", "**State**", "**Owner**", "**Next**",
    "**Closed UTC**", "**Archive UTC**", "**Earlier archives**"}
local placeholders = {unknown=true, pending=true, todo=true, tbd=true, none=true, ["n/a"]=true}

local function substantive_addition(addition)
    if not utf8.len(addition) then return false end
    for _, codepoint in utf8.codes(addition) do
        if (codepoint < 32 and codepoint ~= 9 and codepoint ~= 10 and codepoint ~= 13)
            or (codepoint >= 127 and codepoint <= 159) then return false end
    end
    local substantive = false
    for line in addition:gmatch("[^\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line:sub(1, 2) == "# " or line == "[Overview](README.md)" then return false end
        for _, label in ipairs(phase_metadata) do
            if line:sub(1, #label) == label then return false end
        end
        if not line:find("^[#%[]") then
            local words = line:gsub("^[^%w\128-\255]+", ""):gsub("[^%w\128-\255]+$", "")
            -- The bound Rust result supplies Unicode alphabetic validation.
            -- Reject ASCII-only placeholders and punctuation locally as well.
            if not placeholders[words:lower()] and (words:find("%a") or words:find("[\128-\255]")) then
                substantive = true
            end
        end
    end
    return substantive
end

local function issue_revision_matches(api, update, starting)
    local length, original = issue_start(api, update)
    if not length then return false end
    local before, now = {}, {}
    for _, name in ipairs({"README.md", "repair.md", "review.md", "verification.md"}) do
        local body = read_issue_page(api.root, update.Id, name)
        if not body then return false end
        local current = api.pin(body) .. "\n"
        table.insert(now, current)
        if name == update.Phase .. ".md" then
            local addition = body:sub(length + 1)
            if starting and #body ~= length then return false end
            if not starting and (not substantive_addition(addition) or (length > 0 and body:sub(length, length) ~= "\n"
                and addition:sub(1, 1) ~= "\r" and addition:sub(1, 1) ~= "\n")) then return false end
            table.insert(before, api.pin(body:sub(1, length)) .. "\n")
        else
            table.insert(before, current)
        end
    end
    return api.pin(table.concat(before)) == original
        and (starting or api.pin(table.concat(now)) == update.Finish.revision)
end

local function matches_current_completion(api, row, work)
    local spec = row.Dispatch
    if not api.is_object(spec) or spec.InputPin ~= work.InputPin or spec.Record ~= work.Record then return false end
    local issue, conflict = issue_assignment(row.Id, spec.Record)
    if conflict then return false end
    if not issue then return spec.Issue == nil and work.Issue == nil end
    return issue_start(api, spec.Issue) ~= nil and work.Issue ~= nil
        and spec.Issue.Id == issue and spec.Issue.Id == work.Issue.Id and spec.Issue.Phase == work.Issue.Phase
        and spec.Issue.Start.path == work.Issue.Start.path and spec.Issue.Start.baseline == work.Issue.Start.baseline
end

local function has_current_completion(api, attempts, row)
    for _, item in ipairs(attempts or {}) do
        if not row or matches_current_completion(api, row, item.Work) then
            local updates = completion_records(api, item.Work, item.Events[#item.Events])
            local valid = updates ~= nil
            for _, update in ipairs(updates or {}) do
                if not issue_revision_matches(api, update, false) then
                    valid = false
                    break
                end
            end
            if valid then return true end
        end
    end
    return false
end

local function observation(api, attempt, work, event)
    return api.is_object(event) and event.Attempt == attempt and event.Id == work.Id
        and event.Owner == work.Owner and event.Thread == work.Thread and event.InputPin == work.InputPin
        and event.Verified == true and api.is_pin(event.ProofPin)
end

-- Replay observations on recovery as well as on append. The attempt pins the
-- entire frozen slice, including the assignment, root and pre-delivery turn.
local function status(api, attempt, item)
    if not api.is_object(item) or not api.is_object(item.Work) or not api.is_array(item.Events) then return end
    local w = item.Work
    if not text(w.Id) or not text(w.Assignment) or not text(w.Owner) or not text(w.Thread)
        or not text(w.BeforeTurn) or not api.is_pin(w.InputPin) or type(w.Helper) ~= "boolean"
        or not api.is_array(w.WritePaths) or api.fingerprint(w) ~= attempt then return end
    local state, receipt, sent_pin, pickup_pin, release_pin = "READY", nil, nil, nil, nil
    for _, e in ipairs(item.Events) do
        if not observation(api, attempt, w, e) or e.Envelope ~= item.Envelope then return end
        if e.State == "SENT" and state == "READY" and text(e.DeliveryId) then
            receipt, sent_pin = e.DeliveryId, e.ProofPin
        elseif e.State == "WORKING" and state == "SENT" and e.DeliveryId == receipt
            and e.NewTurn == true and text(e.Turn) and e.Turn ~= w.BeforeTurn and e.ProofPin ~= sent_pin
            and (e.Kind == "action" or e.Kind == "dated-handoff") then
            pickup_pin = e.ProofPin
        elseif e.State == "RELEASED" and state == "WORKING" and e.Released == true
            and e.DeliveryId == receipt and e.ProofPin ~= sent_pin and e.ProofPin ~= pickup_pin then
            release_pin = e.ProofPin
        elseif e.State == "COMPLETED" and state == "RELEASED" and e.DeliveryId == receipt
            and e.ProofPin ~= sent_pin and e.ProofPin ~= pickup_pin and e.ProofPin ~= release_pin
            and completion_records(api, w, e) then
            -- A canonical update is a distinct observation after writer release.
        elseif e.State == "MISSED" and (state == "READY" or state == "SENT")
            and e.NoStart == true and e.Released == true and e.DeliveryId == receipt
            and e.ProofPin ~= sent_pin then
            -- A missing reply or a timeout cannot produce this observation.
        elseif e.State ~= "DENIED" or state ~= "READY" or e.DeliveryId ~= nil then
            return
        end
        state = e.State
    end
    return state
end

-- One receipt covers precisely the attempts in a single parent message.
-- A partial restore must not turn one sibling back into unsent work.
local function envelopes(api, ledger)
    local groups, receipts = {}, {}
    for key, item in pairs(ledger) do
        if not status(api, key, item) or not api.is_pin(item.Envelope) then return false end
        local event, w = item.Events[1], item.Work
        local shared = event and (event.State == "SENT" or event.State == "DENIED" or event.State == "MISSED")
        local binding = api.fingerprint({Owner=w.Owner, Thread=w.Thread,
            State=shared and event.State or "unsent", Receipt=shared and event.DeliveryId or nil,
            Proof=shared and event.ProofPin or nil})
        local group = groups[item.Envelope] or {Binding=binding, Keys={}}
        if group.Binding ~= binding then return false end
        if event and event.State == "MISSED" and event.WholeEnvelope ~= true then
            group.SliceOnlyMiss = true
        end
        if shared and event.DeliveryId then
            local previous = receipts[event.DeliveryId]
            if previous and previous ~= item.Envelope then return false end
            receipts[event.DeliveryId] = item.Envelope
        end
        group.Keys[key] = true
        groups[item.Envelope] = group
    end
    for pin, group in pairs(groups) do
        local attempts = api.sorted_keys(group.Keys)
        if (#attempts > 1 and group.SliceOnlyMiss) or api.fingerprint(attempts) ~= pin then return false end
    end
    return true
end

-- A disposition before delivery applies to the whole parent message.
-- After a confirmed receipt, each slice needs its own disposition.
function observe(api, ledger, event)
    if not api.is_object(ledger) or not api.is_object(event) or not api.is_pin(event.Attempt) then return end
    local key = event.Attempt
    local item = ledger[key]
    if not envelopes(api, ledger) or not item or event.Envelope ~= item.Envelope then return end

    local updated = api.clone(ledger)
    local unsent_miss = event.State == "MISSED" and #item.Events == 0
    local shared = event.State == "SENT" or event.State == "DENIED" or unsent_miss
    for attempt, sibling in pairs(updated) do
        if attempt == key or (shared and sibling.Envelope == item.Envelope) then
            if unsent_miss and attempt ~= key and event.WholeEnvelope ~= true then return end
            local receipt = api.clone(event)
            if attempt ~= key then
                receipt.Attempt, receipt.Id, receipt.InputPin = attempt, sibling.Work.Id, sibling.Work.InputPin
            end
            table.insert(sibling.Events, receipt)
        end
    end
    if not envelopes(api, updated) then return end
    if event.State == "COMPLETED" then
        local updates = completion_records(api, item.Work, event)
        if not updates or item.Work.Root ~= api.root then return end
        for _, update in ipairs(updates) do if not issue_revision_matches(api, update, false) then return end end
    end
    return updated
end

-- Only the reviewed MAIN route supplies cross-chat handoffs. Keep advisory
-- planning available without this optional record, never infer a grant.
function recover(api, review, members, previous)
    local d = review.Delivery
    if not api.is_object(d) or d.By ~= "MAIN" or d.ActiveTurn ~= true or d.Delegation ~= true
        or d.CrossChat ~= true or d.Reconciled ~= true or not api.is_pin(d.AuthorityPin)
        or d.Root ~= api.root or d.Stage ~= review.Stage or not text(review.BatchId)
        or d.BatchId ~= review.BatchId or d.QueuePin ~= review.QueuePin or d.RosterPin ~= review.RosterPin
        or not api.is_object(d.Targets) or not api.is_object(d.Ledger) or not envelopes(api, d.Ledger) then return end
    -- A settled snapshot may outlive an interrupted handoff. Do not accept
    -- an older or empty history in its place. New observations can append.
    if previous and previous.DeliveryHistory ~= nil then
        if not api.is_object(previous.DeliveryHistory) then return end
        for key, prefix in pairs(previous.DeliveryHistory) do
            local saved = d.Ledger[key]
            if not api.is_object(prefix) or not api.is_int(prefix.Count) or prefix.Count < 0
                or not api.is_object(saved) or not api.is_array(saved.Events)
                or prefix.Envelope ~= saved.Envelope
                or #saved.Events < prefix.Count then return end
            local events = api.array()
            for i = 1, prefix.Count do events[i] = saved.Events[i] end
            if api.fingerprint(events) ~= prefix.Pin then return end
        end
    end

    local claims, active, current, blocked = {}, {}, {}, {}
    local active_writers, active_owners, dispatched, legacy, issue_work = {}, {}, {}, {}, {}
    local legacy_issue = {}
    for _, row in ipairs(review.Work) do
        if not api.is_object(row) or not text(row.Id) then return end
        local id = row.Id:lower()
        current[id] = row
        if api.is_object(row.Dispatch) then
            dispatched[id] = true
            local issue, conflict = issue_assignment(row.Id, row.Dispatch.Record)
            if issue or conflict or row.Dispatch.Issue ~= nil then issue_work[id] = true end
        end
    end
    local state = {Ready = api.array(), Status = {}, Held = {}, Ledger = api.clone(d.Ledger)}
    local excluded, managed, completions = {}, {}, {}
    for _, claim in ipairs(review.Claims) do
        if not api.is_object(claim) or not text(claim.Id) then return end
        claims[claim.Id:lower()] = claim
    end
    for key, item in pairs(d.Ledger) do
        local last = item.Events[#item.Events]
        local phase = last and last.State or "READY"
        local w = item.Work
        if w.Stage ~= review.Stage or w.Root ~= api.root then return end
        local id = w.Id:lower()
        local row = current[id]
        local current_pin = row and row.InputPin
        state.Status[key] = phase
        if w.CompletionCheck == true then
            managed[id] = true
            if phase == "COMPLETED" then
                completions[id] = completions[id] or {}
                local attempts = completions[id][w.InputPin] or {}
                completions[id][w.InputPin] = attempts
                table.insert(attempts, item)
            end
        end
        if phase == "MISSED" then
            -- Exclude only this owner for this slice. Never lend its helper
            -- allocation to another parent or replay the whole proposal.
            excluded[id] = excluded[id] or {}
            excluded[id][w.Owner:lower()] = true
        elseif phase == "RELEASED" or phase == "COMPLETED" then
            -- Loss of a completion record cannot authorize replay.
            if current_pin == w.InputPin then
                blocked[id] = blocked[id] or "already-released"
                if w.CompletionCheck == nil then
                    local issue, conflict = issue_assignment(w.Id, w.Record)
                    if issue or conflict or issue_work[id] then
                        blocked[id] = "legacy-issue-completion"
                        legacy_issue[id] = w.InputPin
                    else
                        legacy[id] = w.InputPin
                    end
                end
            end
        elseif phase == "DENIED" then
            blocked[id] = "denied"
        else
            if not reserve_active(api, w, active, active_writers, active_owners) then return end
            -- Preserve the old writer even when the roster, input or batch
            -- changed, or MAIN has not yet materialized the claim in Claims.
            local claim = claims[id]
            if claim then
                if claim.Owner ~= w.Owner or claim.Helper ~= w.Helper or not api.is_array(claim.WritePaths)
                    or api.fingerprint(api.file_set(claim.WritePaths)) ~= api.fingerprint(api.file_set(w.WritePaths)) then
                    return
                end
            else
                table.insert(review.Claims, {Id=w.Id, Owner=w.Owner, Helper=w.Helper, WritePaths=api.clone(w.WritePaths)})
            end
            if members[w.Owner] ~= w.Thread then state.Held[w.Id] = "owner-changed"
            elseif current_pin ~= w.InputPin or w.BatchId ~= review.BatchId then state.Held[w.Id] = "input-changed"
            elseif phase ~= "WORKING" then state.Held[w.Id] = "pickup-unconfirmed" end
        end
    end
    for id, pin in pairs(review.Completed) do
        if not text(id) or not api.is_pin(pin) then return end
        local key = id:lower()
        if issue_id(id:upper()) or issue_work[key] or managed[key] or legacy_issue[key] == pin
            or (dispatched[key] and legacy[key] ~= pin) then
            local row = current[key]
            -- An older pin remains replayable history. Only a same-pin row
            -- can consume the completion as its own in intake.
            if row and row.InputPin ~= pin then row = nil end
            if not has_current_completion(api, completions[key] and completions[key][pin], row) then return end
        end
    end
    for _, row in ipairs(review.Work) do
        if blocked[row.Id:lower()] then state.Held[row.Id] = blocked[row.Id:lower()] end
    end
    return state, excluded
end

local function target(api, delivery, members, owner)
    local entry = delivery.Targets[owner]
    return owner ~= "MAIN" and api.is_object(entry) and entry.Verified == true
        and text(entry.BeforeTurn) and text(entry.Thread) and entry.Thread == members[owner]
end

-- Filter only the offers. The coordinating parent, actual claims, paths,
-- prerequisite checks and net allocation budget still use the full review.
function eligible(api, review, members, ready, handoff, excluded, deferred)
    local result, active_owners = {}, {}
    for _, item in pairs(handoff.Ledger) do
        if active_item(item) then
            active_owners[item.Work.Thread:lower()] = item.Work.Owner:lower()
        end
    end
    for _, row in ipairs(ready) do
        local spec, reason = row.Dispatch, nil
        local issue, conflict = issue_assignment(row.Id, api.is_object(spec) and spec.Record or nil)
        if not api.is_object(spec) or spec.By ~= "MAIN" or spec.Approved ~= true or spec.Reserved ~= true
            or spec.InputPin ~= row.InputPin or not text(spec.Objective) or not text(spec.Reviewer)
            or not text(spec.Stop) or not locator(spec.Record) then
            reason = "dispatch-scope"
        elseif conflict or (issue and (not issue_start(api, spec.Issue) or spec.Issue.Id ~= issue
            or not issue_revision_matches(api, spec.Issue, true)))
            or (not issue and spec.Issue ~= nil) then
            reason = "dispatch-issue-baseline"
        else
            local skip = excluded[row.Id:lower()] or {}
            local owners = api.array()
            for _, name in ipairs(row.EligibleOwners) do
                if not skip[name:lower()] and name:lower() ~= spec.Reviewer:lower()
                    and target(api, review.Delivery, members, name) then
                    local prior = active_owners[members[name]:lower()]
                    if not prior or prior == name:lower() then table.insert(owners, name) end
                end
            end
            if #owners == 0 then reason = "dispatch-owner"
            else
                row.EligibleOwners = owners
                table.insert(result, row)
            end
        end
        if reason then handoff.Held[row.Id], deferred[row.Id] = reason, reason end
    end
    return result
end

-- Recovery uses the persisted ledger, not the transient Ready output.
-- Match historical envelopes even for an omitted key, so a delayed bare
-- wake cannot resolve to later work on the same thread.
function lookup(api, ledger, thread, key)
    if not text(thread) or (key ~= nil and (not text(key) or #key > 64 or key:find("[^0-9A-F]"))) then
        return nil, "lookup-scope"
    end
    if not api.is_object(ledger) or not envelopes(api, ledger) then return nil, "lookup-ledger" end
    local ids, writers, owners, candidates, files = {}, {}, {}, {}, {}
    for _, attempt in ipairs(api.sorted_keys(ledger)) do
        local item = ledger[attempt]
        local work, pin = item.Work, item.Envelope
        local active = active_item(item)
        if active and not reserve_active(api, work, ids, writers, owners) then return nil, "lookup-conflict" end
        if work.Thread == thread then
            local file = locator(work.Record)
            local previous = files[pin]
            if not file or previous == false or (previous and previous ~= file) then
                files[pin] = false
            else
                files[pin] = file
            end
        end
        if work.Thread == thread and (not key or pin:sub(1, #key) == key) then
            local candidate = candidates[pin]
            if not candidate then
                candidate = {Envelope=pin, Owner=work.Owner, Thread=thread, Slices=api.array()}
                candidates[pin] = candidate
            end
            if active then
                local file, anchor = locator(work.Record)
                if not file then return nil, "lookup-record" end
                table.insert(candidate.Slices, {Attempt=attempt, Id=work.Id, Record=work.Record,
                    File=file, Anchor=anchor})
            end
        end
    end
    local pins = api.sorted_keys(candidates)
    if #pins > 1 then return nil, "lookup-ambiguous" end
    local result = pins[1] and candidates[pins[1]]
    if not result or #result.Slices == 0 then return nil, "lookup-missing" end
    result.File = files[result.Envelope]
    if not result.File then return nil, "lookup-record" end
    return result
end

local function unique_prefix(history, pin)
    local length = 0
    for other in pairs(history or {}) do
        if other ~= pin then
            local common = 0
            while pin:sub(common + 1, common + 1) == other:sub(common + 1, common + 1) do
                common = common + 1
            end
            length = math.max(length, common + 1)
        end
    end
    if length > 0 then return pin:sub(1, length) end
end

function prepare(api, review, plan, ready, handoff)
    if not plan then return handoff end
    local rows, owners, history = {}, {}, {}
    for _, item in pairs(handoff.Ledger) do
        local thread = item.Work.Thread
        history[thread] = history[thread] or {}
        history[thread][item.Envelope] = true
    end
    for _, row in ipairs(ready) do rows[row.Id] = row end
    for owner in pairs(plan.ByOwner) do owners[owner] = true end
    for owner in pairs(plan.ByHelper) do owners[owner] = true end
    local d = review.Delivery
    for _, owner in ipairs(api.sorted_keys(owners)) do
        local actor = d.Targets[owner]
        local envelope = {Owner=owner, Thread=actor.Thread, Slices=api.array()}
        local writable, mixed = false, false
        local function add(id, helper)
            local row = rows[id]
            local spec = row.Dispatch
            local file = locator(spec.Record)
            if not file or (envelope.File and envelope.File ~= file) then mixed = true end
            envelope.File = envelope.File or file
            local work = {
                Stage=review.Stage, BatchId=review.BatchId, Root=api.root, QueuePin=review.QueuePin,
                RosterPin=review.RosterPin, AuthorityPin=d.AuthorityPin, Owner=owner, Thread=actor.Thread,
                BeforeTurn=actor.BeforeTurn, Id=id, Assignment=row.Parallel.Assignment, Parent=row.Parallel.Parent,
                InputPin=row.InputPin, WritePaths=api.clone(row.WritePaths), Requires=api.clone(row.Requires),
                Helper=helper, Objective=spec.Objective, Record=spec.Record, Reviewer=spec.Reviewer, Stop=spec.Stop,
                CompletionCheck=true, Issue=spec.Issue and api.clone(spec.Issue) or nil
            }
            local key = api.fingerprint(work)
            if handoff.Ledger[key] then raise("Duplicate delivery attempt for %s", id) end
            table.insert(envelope.Slices, {Attempt=key, Work=work,
                IntegrationOwner=#work.WritePaths > 0 and work.Owner or false})
            writable = writable or #work.WritePaths > 0
        end
        if plan.ByOwner[owner] then add(plan.ByOwner[owner], false) end
        for _, id in ipairs(plan.ByHelper[owner] or {}) do add(id, true) end
        if mixed then
            -- The plan is advisory. Keep each proposed obligation visible,
            -- but publish no READY attempt or partial wake for this owner.
            for _, slice in ipairs(envelope.Slices) do
                handoff.Held[slice.Work.Id] = "dispatch-record-conflict"
            end
        else
            local keys = {}
            for _, slice in ipairs(envelope.Slices) do keys[slice.Attempt] = true end
            envelope.Envelope = api.fingerprint(api.sorted_keys(keys))
            for _, slice in ipairs(envelope.Slices) do
                slice.Envelope = envelope.Envelope
                handoff.Ledger[slice.Attempt] = {Work=api.clone(slice.Work), Events=api.array(),
                    Envelope=envelope.Envelope}
                handoff.Status[slice.Attempt] = "READY"
            end
            envelope.Lookup = unique_prefix(history[actor.Thread], envelope.Envelope)
            local wake = writable and "Read" or "Check"
            envelope.Message = envelope.Lookup and (wake .. " " .. envelope.Lookup) or wake
            table.insert(handoff.Ready, envelope)
        end
    end
    return handoff
end
