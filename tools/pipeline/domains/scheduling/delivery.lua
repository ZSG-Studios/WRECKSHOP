-- Active-turn bridge. MAIN persists the returned ledger in the existing
-- schedule BEFORE sending any Ready envelope. No app, file or clock access.
local function text(value)
    return type(value) == "string" and value ~= "" and not value:find("%c")
        and not value:find("^%s") and not value:find("%s$")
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
    local state, receipt, sent_pin, pickup_pin = "READY", nil, nil, nil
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
            -- MAIN separately supplies completion evidence in review.Completed.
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
    if envelopes(api, updated) then return updated end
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

    local claims, active, inputs, blocked = {}, {}, {}, {}
    for _, row in ipairs(review.Work) do
        if not api.is_object(row) or not text(row.Id) then return end
        inputs[row.Id:lower()] = row.InputPin
    end
    local state = {Ready = api.array(), Status = {}, Held = {}, Ledger = api.clone(d.Ledger)}
    local excluded = {}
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
        state.Status[key] = phase
        if phase == "MISSED" then
            -- Exclude only this owner for this slice. Never lend its helper
            -- allocation to another parent or replay the whole proposal.
            excluded[id] = excluded[id] or {}
            excluded[id][w.Owner:lower()] = true
        elseif phase == "RELEASED" then
            -- Loss of a completion record cannot authorize replay.
            if inputs[id] == w.InputPin then blocked[id] = blocked[id] or "already-released" end
        elseif phase == "DENIED" then
            blocked[id] = "denied"
        else
            if active[id] then return end
            active[id] = true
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
            elseif inputs[id] ~= w.InputPin or w.BatchId ~= review.BatchId then state.Held[w.Id] = "input-changed"
            elseif phase ~= "WORKING" then state.Held[w.Id] = "pickup-unconfirmed" end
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
    local result = {}
    for _, row in ipairs(ready) do
        local spec, reason = row.Dispatch, nil
        if not api.is_object(spec) or spec.By ~= "MAIN" or spec.Approved ~= true or spec.Reserved ~= true
            or spec.InputPin ~= row.InputPin or not text(spec.Objective) or not text(spec.Reviewer)
            or not text(spec.Stop) or not text(spec.Record) then
            reason = "dispatch-scope"
        else
            local skip = excluded[row.Id:lower()] or {}
            local owners = api.array()
            for _, name in ipairs(row.EligibleOwners) do
                if not skip[name:lower()] and name:lower() ~= spec.Reviewer:lower()
                    and target(api, review.Delivery, members, name) then
                    table.insert(owners, name)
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

function prepare(api, review, plan, ready, handoff)
    if not plan then return handoff end
    local rows, owners = {}, {}
    for _, row in ipairs(ready) do rows[row.Id] = row end
    for owner in pairs(plan.ByOwner) do owners[owner] = true end
    for owner in pairs(plan.ByHelper) do owners[owner] = true end
    local d = review.Delivery
    for _, owner in ipairs(api.sorted_keys(owners)) do
        local actor = d.Targets[owner]
        local envelope = {Owner=owner, Thread=actor.Thread, Slices=api.array()}
        local lines = {"MAIN source assignment " .. review.BatchId .. " for " .. owner .. " in " .. api.root,
                       "Record each actual start and release in the named handoff. Return one combined result.",
                       "Keep existing holds and independent review. No tests or cross-chat forwarding."}
        if plan.ByHelper[owner] then
            table.insert(lines, "Start the marked helper slices together within the approved allocation.")
        end
        local function add(id, helper)
            local row = rows[id]
            local spec = row.Dispatch
            local work = {
                Stage=review.Stage, BatchId=review.BatchId, Root=api.root, QueuePin=review.QueuePin,
                RosterPin=review.RosterPin, AuthorityPin=d.AuthorityPin, Owner=owner, Thread=actor.Thread,
                BeforeTurn=actor.BeforeTurn, Id=id, Assignment=row.Parallel.Assignment, Parent=row.Parallel.Parent,
                InputPin=row.InputPin, WritePaths=api.clone(row.WritePaths), Requires=api.clone(row.Requires),
                Helper=helper, Objective=spec.Objective, Record=spec.Record, Reviewer=spec.Reviewer, Stop=spec.Stop
            }
            local key = api.fingerprint(work)
            if handoff.Ledger[key] then raise("Duplicate delivery attempt for %s", id) end
            handoff.Ledger[key] = {Work=work, Events=api.array()}
            handoff.Status[key] = "READY"
            table.insert(envelope.Slices, {Attempt=key, Work=api.clone(work),
                IntegrationOwner=#work.WritePaths > 0 and work.Owner or false})
            -- Derive integration responsibility from the actual allocation.
            -- Parent coordinates the combined result, never inherits file rights.
            local integration = "read-only; report findings to " .. work.Parent
            if #work.WritePaths > 0 then
                integration = "Integration owner: " .. work.Owner ..
                    ". Land the change on the reserved paths and verify the installed source." ..
                    " A patch alone is incomplete. Report any conflicting writer and release trigger." ..
                    " Coordinate the combined result with " .. work.Parent
            end
            table.insert(lines, table.concat({
                helper and "Helper" or "Primary", id, work.Assignment, work.Objective,
                integration, "inputs " .. work.InputPin,
                "writes " .. (#work.WritePaths == 0 and "none" or table.concat(work.WritePaths, ", ")),
                "requires " .. (#work.Requires == 0 and "none" or table.concat(work.Requires, ", ")),
                "review " .. work.Reviewer, "stop " .. work.Stop, "record " .. work.Record, "attempt " .. key
            }, " | "))
        end
        if plan.ByOwner[owner] then add(plan.ByOwner[owner], false) end
        for _, id in ipairs(plan.ByHelper[owner] or {}) do add(id, true) end
        local keys = {}
        for _, slice in ipairs(envelope.Slices) do keys[slice.Attempt] = true end
        envelope.Envelope = api.fingerprint(api.sorted_keys(keys))
        for _, slice in ipairs(envelope.Slices) do
            slice.Envelope = envelope.Envelope
            handoff.Ledger[slice.Attempt].Envelope = envelope.Envelope
        end
        envelope.Message = table.concat(lines, "\n")
        table.insert(handoff.Ready, envelope)
    end
    return handoff
end
