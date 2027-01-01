-- MAIN supplies reviewed source work only. A queue row, offer or checkpoint
-- cannot wake a chat, release a test, or establish pickup.
local parallel = import("parallel", {rootdir = os.scriptdir(), anonymous = true})
local coverage = import("coverage", {rootdir = os.scriptdir(), anonymous = true})
local roles = import("roles", {rootdir = os.scriptdir(), anonymous = true})
local delivery = import("delivery", {rootdir = os.scriptdir(), anonymous = true})

local function exact_text(value)
    return type(value) == "string" and value ~= "" and not value:find("^%s") and not value:find("%s$")
end

local function text_list(api, values)
    if not api.is_array(values) then return false end
    for _, value in ipairs(values) do
        if not exact_text(value) then return false end
    end
    return true
end

local function read_record(file)
    local text
    try {
        function ()
            text = io.readfile(file, {encoding = "binary"})
            -- Preserve line endings in pinned records, excluding a UTF-8 BOM.
            text = text:gsub("^\239\187\191", "")
        end,
        catch { function () text = nil end }
    }
    return text
end

-- MAIN expands directory reservations and resolves filesystem aliases first.
-- Fold ASCII case and separator aliases without normalizing UTF-8 spellings.
local function file_set(api, paths)
    if not api.is_list(paths) then raise("Expected a list of repository-relative files") end
    local result = {}
    for _, file in ipairs(paths) do
        if type(file) ~= "string" or file == "" or file:find('[%z\1-\31:*?"<>|]') then
            raise("Expected an exact repository-relative file")
        end
        local key = file:gsub("\\", "/"):gsub("[A-Z]", string.lower)
        if key:find("^/") or key:find("//") or key:find("/$") or key:find("[. ]/") or key:find("[. ]$") then
            raise("Expected an exact repository-relative file")
        end
        result[key] = true
    end
    return result
end

local function overlaps(files, reserved)
    for file in pairs(files) do
        if reserved[file] then return true end
    end
    return false
end

local function same_files(left, right)
    for file in pairs(left) do if not right[file] then return false end end
    for file in pairs(right) do if not left[file] then return false end end
    return true
end

local function current_review(api, review, previous, queue, roster)
    if type(queue) ~= "string" or type(roster) ~= "string" or not roster:find("%S")
        or not api.is_int(review.Stage) or review.Stage < 1
        or review.QueuePin ~= api.pin(queue) or review.RosterPin ~= api.pin(roster)
        or not api.is_object(review.Completed) or not api.is_object(review.HelperSlots)
        or not api.is_int(review.FreeHelpers) or review.FreeHelpers < 0
        or not api.is_array(review.Work) or not api.is_array(review.Claims)
        or (review.Events ~= nil and not text_list(api, review.Events)) then return false end
    if previous ~= nil and (type(previous) ~= "table" or previous.Settled ~= true
        or previous.Valid ~= true or not api.valid_products(previous.Products, review.Stage)
        or not api.is_object(previous.Rechecks) or not text_list(api, previous.ObservedEvents)
        or not api.is_pin(previous.Routing) or not api.is_pin(previous.Workflow)
        or previous.Stage ~= review.Stage or previous.CurrentStage ~= review.Stage) then return false end
    if previous then
        for key, trigger in pairs(previous.Rechecks) do
            if not exact_text(key) or key ~= key:lower() or not exact_text(trigger) then return false end
        end
    end
    for _, field in ipairs({"ReservedPaths", "UnavailableOwners", "AvailableOwners",
                            "HelperOnlyParents", "OwnerFacts", "Released"}) do
        if not text_list(api, review[field]) then return false end
    end
    return true
end

-- Resolve claims across the complete work list before offering even the first
-- row. A disputed claim protects both the original and requested file sets.
local function reservations(api, review)
    local ids, writes, claims, writers = {}, {}, {}, {}
    local reserved, busy, deferred = api.file_set(review.ReservedPaths), {}, {}
    for _, row in ipairs(review.Work) do
        if type(row) ~= "table" or not exact_text(row.Id) or ids[row.Id:lower()]
            or not api.is_array(row.WritePaths) or not text_list(api, row.Requires)
            or not text_list(api, row.EligibleOwners) or not api.is_pin(row.InputPin) then return nil end
        ids[row.Id:lower()] = row.Id
        writes[row.Id] = api.file_set(row.WritePaths)
    end
    for _, claim in ipairs(review.Claims) do
        if type(claim) ~= "table" or not exact_text(claim.Id) or not exact_text(claim.Owner)
            or type(claim.Helper) ~= "boolean" or not api.is_array(claim.WritePaths)
            or claims[claim.Id:lower()] then return nil end
        local id = ids[claim.Id:lower()] or claim.Id
        claims[claim.Id:lower()] = true
        if not claim.Helper then busy[claim.Owner:lower()] = true end
        local files = api.file_set(claim.WritePaths)
        for file in pairs(files) do
            reserved[file] = true
            if writers[file] then
                deferred[writers[file]], deferred[id] = "claim-conflict", "claim-conflict"
            else
                writers[file] = id
            end
        end
        if writes[id] then
            for file in pairs(writes[id]) do reserved[file] = true end
            deferred[id] = deferred[id] or (same_files(files, writes[id]) and "claimed" or "claim-conflict")
        end
    end
    return {reserved = reserved, writes = writes, busy = busy, deferred = deferred}
end

local function eligible_work(api, review, state, holds)
    local completed, released, writers, ready = {}, {}, {}, {}
    local deferred = state.deferred
    for id, pin in pairs(review.Completed) do
        if not exact_text(id) or completed[id:lower()] or not api.is_pin(pin) then return nil end
        completed[id:lower()] = pin
    end
    for _, release in ipairs(review.Released) do released[release] = true end
    -- Resolve dependencies before protecting disputed writes. A dormant
    -- successor cannot reserve the file its own predecessor needs to release.
    -- Explicit reservations and outstanding claims were already protected.
    for _, row in ipairs(review.Work) do
        local id = row.Id
        if not deferred[id] then
            if completed[id:lower()] == row.InputPin then
                deferred[id] = "completed"
            else
                for _, prerequisite in ipairs(row.Requires) do
                    if not released[prerequisite] then
                        deferred[id] = "prerequisite"
                        break
                    end
                end
                if holds[id] then
                    if not deferred[id] then
                        for file in pairs(state.writes[id]) do state.reserved[file] = true end
                    end
                    deferred[id] = holds[id]
                end
            end
        end
    end
    for _, row in ipairs(review.Work) do
        local id = row.Id
        if not deferred[id] then
            local files = state.writes[id]
            if overlaps(files, state.reserved) then
                deferred[id] = "reserved"
            else
                for file in pairs(files) do
                    if writers[file] then
                        deferred[writers[file]], deferred[id] = "overlap", "overlap"
                    else
                        writers[file] = id
                    end
                end
            end
        end
    end
    for _, row in ipairs(review.Work) do
        if not deferred[row.Id] then ready[#ready + 1] = row end
    end
    return ready
end

local function available_owners(review, busy, members)
    local unavailable, free, supervisors = {}, {}, {}
    for _, owner in ipairs(review.UnavailableOwners) do unavailable[owner:lower()] = true end
    for _, owner in ipairs(review.AvailableOwners) do
        if members[owner] and not unavailable[owner:lower()] and not busy[owner:lower()] then
            free[#free + 1] = owner
        end
    end
    for _, owner in ipairs(review.HelperOnlyParents) do
        if members[owner] and not unavailable[owner:lower()] then supervisors[#supervisors + 1] = owner end
    end
    return free, supervisors
end

function install(api)
    function api.observe_delivery(ledger, event)
        return delivery.observe(api, ledger, event)
    end

    function api.file_set(paths)
        return file_set(api, paths)
    end

    -- Reconcile live deliveries, jobs, reservations and releases before each
    -- call, including same-queue events. Omit previous on recovery. Pending and
    -- unknown deliveries stay claimed until their actual disposition is known.
    -- Use JSON arrays (api.array() when empty), objects for Completed and
    -- HelperSlots, and net FreeHelpers after active and promised allocations.
    -- Events is the reviewed cumulative set of recheck events. On recovery
    -- rebuild it from the existing handoff, including returned Rechecks even
    -- if there was a proposal and hence no checkpoint. Batch is evidence only.
    -- After a failed pickup remove only the released claim and adjust availability.
    function api.turn(review, previous, queue, roster, directory)
        local hold = {Reconcile = true}
        if type(review) ~= "table" or review.SourceAllowed ~= true or review.Reconciled ~= true then
            return hold
        end
        if queue == nil then queue = read_record(path.join(api.root, ".data", "team", "Queue.md")) end
        if roster == nil then roster = read_record(path.join(api.root, ".data", "team", "Sessions.md")) end
        if directory == nil then directory = read_record(path.join(api.root, "markdowns", "team-codex.md")) end
        if type(directory) ~= "string" or not current_review(api, review, previous, queue, roster) then return hold end
        local members = roles.resolve(directory, roster)
        if #api.sorted_keys(members) == 0 then return hold end
        local view = api.view(queue, review.Stage, roster, review.OwnerFacts, review.Released)
        if not view.Valid or view.CurrentStage ~= review.Stage then return hold end
        local handoff, excluded
        if review.Delivery ~= nil then
            -- Materialize outstanding attempts before checking claims or paths.
            -- Mutate only a private copy, never the reviewed input or ledger.
            review = api.clone(review)
            handoff, excluded = delivery.recover(api, review, members, previous)
            if not handoff then return hold end
        else
            if previous and previous.DeliveryHistory ~= nil then return hold end
            local routed = {}
            for _, row in ipairs(review.Work) do
                if api.is_object(row) and exact_text(row.Id) and api.is_object(row.Dispatch) then
                    routed[row.Id:lower()] = true
                end
            end
            for id in pairs(review.Completed) do
                if type(id) == "string" and (delivery.issue_assignment(id) or routed[id:lower()]) then
                    return hold
                end
            end
        end
        local state = reservations(api, review)
        if not state then return hold end
        -- Assess all originals before filtering claimed, blocked or completed
        -- rows. Never let a partial schedule masquerade as full coverage.
        local groups, holds, unidentified, consumed, observed =
            parallel.assess(api, review, state.writes, previous, members)
        if handoff then
            for id, reason in pairs(handoff.Held) do holds[id] = reason end
        end
        local ready = eligible_work(api, review, state, holds)
        if not ready then return hold end
        if handoff then
            ready = delivery.eligible(api, review, members, ready, handoff, excluded, state.deferred)
        end
        view.Routing = api.fingerprint({Source = view.Routing, Members = members,
                                        Delivery = handoff ~= nil,
                                        Assignments = groups, Unidentified = unidentified})
        local free, supervisors = available_owners(review, state.busy, members)
        local result = api.dispatch({
            View = view, Previous = previous, Work = ready, AvailableOwners = free,
            PrimaryOnly = handoff ~= nil and review.Delivery.Helpers ~= true,
            HelperOnlyParents = supervisors, HelperSlots = review.HelperSlots, FreeHelpers = review.FreeHelpers
        })
        local plan, checkpoint = result.Plan, nil
        local counts = coverage.summarize(api, review, groups, plan, unidentified)
        if not counts then return hold end
        if handoff then delivery.prepare(api, review, plan, ready, handoff) end
        if not plan or (#api.sorted_keys(plan.ByOwner) == 0 and #api.sorted_keys(plan.ByHelper) == 0) then
            -- Retain only after documenting actual blockers. An unclaimed
            -- proposal never becomes a settled checkpoint.
            checkpoint = result.Snapshot
            if not checkpoint then return hold end
            checkpoint.Settled, checkpoint.WorkflowRows, checkpoint.Rechecks = true, nil, api.clone(consumed)
            checkpoint.ObservedEvents = api.clone(observed)
            if handoff then
                checkpoint.DeliveryHistory = {}
                for key, item in pairs(handoff.Ledger) do
                    checkpoint.DeliveryHistory[key] = {
                        Count=#item.Events, Pin=api.fingerprint(item.Events), Envelope=item.Envelope
                    }
                end
            end
        end
        local recovery
        if review.MissedCheck ~= nil then
            recovery = api.recovery_check(review.MissedCheck, review.RecoveryHistory)
        end
        return {Reconcile = false, Plan = plan, Checkpoint = checkpoint, Deferred = state.deferred, Recovery = recovery,
                Assignments = groups, Unidentified = unidentified, Rechecks = consumed,
                ObservedEvents = observed, Coverage = counts, Handoff = handoff}
    end
end
