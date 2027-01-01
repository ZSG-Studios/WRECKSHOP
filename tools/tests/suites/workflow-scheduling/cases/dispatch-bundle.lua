local function release_writer(t, fixture, slice)
    local release = fixture.event(slice, "RELEASED")
    release.DeliveryId = fixture.delivery.Ledger[slice.Attempt].Events[1].DeliveryId
    release.ProofPin, release.Released = t.scope, true
    return fixture.record(release)
end

local function shortest_key_after(offered, prior)
    local key = offered.Lookup
    return type(key) == "string" and #key > 0 and offered.Envelope:sub(1, #key) == key
        and prior.Envelope:sub(1, #key) ~= key
        and prior.Envelope:sub(1, #key - 1) == key:sub(1, -2)
end

local function later_after_release(t)
    local fixture = t.fixture("dispatch_fixtures")
    fixture.review.Work = {fixture.a}
    local original = fixture.persist().Ready[1]
    local primary = original.Slices[1]
    if original.Lookup ~= nil or original.Message ~= "Read" or #original.Slices ~= 1
        or not fixture.record(fixture.sent(primary)) or not release_writer(t, fixture, primary) then return false end
    local retired, retired_reason = fixture.lookup(original.Thread)
    if retired or retired_reason ~= "lookup-missing" then return false end

    fixture.a.InputPin, fixture.a.Dispatch.InputPin = t.waiterPin, t.waiterPin
    local handoff = fixture.persist()
    local later = handoff.Ready[1]
    if #handoff.Ready ~= 1 or later.Thread ~= original.Thread or #later.Slices ~= 1
        or later.Slices[1].Attempt == primary.Attempt or later.Slices[1].Work.InputPin ~= t.waiterPin
        or handoff.Status[primary.Attempt] ~= "RELEASED" or not shortest_key_after(later, original)
        or later.Message ~= "Read " .. later.Lookup then return false end
    local stale, stale_reason = fixture.lookup(original.Thread)
    local historical, historical_reason = fixture.lookup(original.Thread, original.Envelope)
    local current = fixture.lookup(later.Thread, later.Lookup)
    return not stale and stale_reason == "lookup-ambiguous"
        and not historical and historical_reason == "lookup-missing"
        and current and current.Envelope == later.Envelope and #current.Slices == 1
        and current.Slices[1].Attempt == later.Slices[1].Attempt
end

function run(t)
    local layouts = {
        {PrimaryWrites = false, HelperWrites = false, Message = "Check"},
        {PrimaryWrites = false, HelperWrites = true, Message = "Read"},
        {PrimaryWrites = true, HelperWrites = false, Message = "Read"}
    }
    for _, layout in ipairs(layouts) do
        local mixed = t.fixture("dispatch_fixtures")
        mixed.split()
        if not layout.PrimaryWrites then mixed.a.WritePaths = t.api.array() end
        if not layout.HelperWrites then mixed.c.WritePaths = t.api.array() end
        local ready = mixed.turn().Handoff.Ready
        if #ready ~= 1 or ready[1].File ~= mixed.bundle_file
            or #ready[1].Slices ~= 2 or ready[1].Message ~= layout.Message then return false end
        local primary, helper = ready[1].Slices[1], ready[1].Slices[2]
        if primary.Work.Id ~= "A" or helper.Work.Id ~= "C"
            or primary.IntegrationOwner ~= (layout.PrimaryWrites and "one" or false)
            or helper.IntegrationOwner ~= (layout.HelperWrites and "one" or false) then return false end
    end

    for _, writable in ipairs({false, true}) do
        local helper_only = t.fixture("dispatch_fixtures")
        helper_only.split()
        helper_only.review.Claims = {helper_only.claim_a}
        helper_only.review.AvailableOwners = {"two", "three"}
        helper_only.review.HelperOnlyParents = {"one"}
        if not writable then helper_only.c.WritePaths = t.api.array() end
        local ready = helper_only.turn().Handoff.Ready
        if #ready ~= 1 or ready[1].Owner ~= "one" or ready[1].Thread ~= "thread-1"
            or ready[1].File ~= helper_only.bundle_file or #ready[1].Slices ~= 1
            or ready[1].Message ~= (writable and "Read" or "Check") then
            return false
        end
        local helper = ready[1].Slices[1]
        if helper.Work.Id ~= "C" or helper.Work.Helper ~= true or helper.Work.Assignment ~= "AC"
            or helper.Work.Owner ~= "one" or helper.Work.Parent ~= "one" or helper.Work.InputPin ~= t.other
            or helper.Work.WritePaths[1] ~= (writable and "src/c.rs" or nil)
            or helper.IntegrationOwner ~= (writable and "one" or false) then return false end
    end

    local shared = t.fixture("dispatch_fixtures")
    shared.split()
    shared.review.HelperSlots, shared.review.FreeHelpers = {}, 0
    local original = shared.persist().Ready[1]
    if #original.Slices ~= 1 or original.Slices[1].Work.Id ~= "A"
        or original.Lookup ~= nil or original.Message ~= "Read" then return false end
    local primary = original.Slices[1]
    local first_lookup = shared.lookup(original.Thread)
    if not first_lookup or first_lookup.Envelope ~= original.Envelope or #first_lookup.Slices ~= 1
        or first_lookup.Slices[1].Attempt ~= primary.Attempt then return false end
    if not shared.record(shared.sent(primary)) then return false end
    shared.review.HelperOnlyParents = {"one"}
    shared.review.HelperSlots, shared.review.FreeHelpers = {one = 1}, 1
    local follow_up = shared.turn().Handoff
    local offered = follow_up.Ready[1]
    if #follow_up.Ready ~= 1 or offered.Thread ~= original.Thread or #offered.Slices ~= 1
        or follow_up.Status[primary.Attempt] ~= "WORKING" then return false end
    local key = offered.Lookup
    if not shortest_key_after(offered, original) or offered.Message ~= "Read " .. key
        or offered.Slices[1].Work.Id ~= "C"
        or offered.Slices[1].Work.Helper ~= true or offered.Slices[1].IntegrationOwner ~= "one" then
        return false
    end

    -- Lookup must be repeatable from the persisted ledger without mutating it.
    shared.delivery.Ledger = t.api.clone(follow_up.Ledger)
    local ledger_pin = t.api.fingerprint(shared.delivery.Ledger)
    local unkeyed, why = shared.lookup(original.Thread)
    if unkeyed or why ~= "lookup-ambiguous" then return false end
    local found = shared.lookup(offered.Thread, key)
    local duplicate = shared.lookup(offered.Thread, key)
    if not found or not duplicate or t.api.fingerprint(found) ~= t.api.fingerprint(duplicate)
        or t.api.fingerprint(shared.delivery.Ledger) ~= ledger_pin
        or found.Envelope ~= offered.Envelope or found.Owner ~= offered.Owner
        or found.Thread ~= offered.Thread or found.File ~= shared.bundle_file or #found.Slices ~= 1 then return false end
    local locator = found.Slices[1]
    if locator.Id ~= "C" or locator.Attempt ~= offered.Slices[1].Attempt
        or locator.Record ~= shared.c.Dispatch.Record
        or locator.Anchor ~= "helper-c" or locator.WritePaths ~= nil or locator.Objective ~= nil then return false end
    local prior = shared.lookup(original.Thread, original.Envelope)
    local absent, missing = shared.lookup("thread-2", key)
    local bad_key, bad_scope = shared.lookup(original.Thread, "not-a-prefix")
    if not prior or #prior.Slices ~= 1 or prior.Slices[1].Attempt ~= primary.Attempt
        or absent or missing ~= "lookup-missing" or bad_key or bad_scope ~= "lookup-scope" then return false end

    local conflict = t.api.clone(shared.delivery.Ledger)
    local helper_attempt = offered.Slices[1].Attempt
    local conflicting = conflict[helper_attempt]
    conflict[helper_attempt] = nil
    conflicting.Work.Id = primary.Work.Id
    local conflicting_attempt = t.api.fingerprint(conflicting.Work)
    conflicting.Envelope = t.api.fingerprint({conflicting_attempt})
    conflict[conflicting_attempt] = conflicting
    local wrong, conflict_reason = shared.lookup(original.Thread, nil, conflict)
    if wrong or conflict_reason ~= "lookup-conflict" then return false end

    conflict[conflicting_attempt] = nil
    conflicting.Work.Id, conflicting.Work.Record = locator.Id, "../wrong.md"
    local malformed_attempt = t.api.fingerprint(conflicting.Work)
    conflicting.Envelope = t.api.fingerprint({malformed_attempt})
    conflict[malformed_attempt] = conflicting
    local malformed, record_reason = shared.lookup(original.Thread, conflicting.Envelope, conflict)
    if malformed or record_reason ~= "lookup-record" then return false end

    if not release_writer(t, shared, primary) then return false end
    local released_pin = t.api.fingerprint(shared.delivery.Ledger)
    local stale, stale_reason = shared.lookup(original.Thread, original.Envelope)
    local bare, bare_reason = shared.lookup(original.Thread)
    local remaining = shared.lookup(offered.Thread, key)
    if stale or stale_reason ~= "lookup-missing" or bare or bare_reason ~= "lookup-ambiguous"
        or not remaining or t.api.fingerprint(remaining) ~= t.api.fingerprint(found)
        or t.api.fingerprint(shared.delivery.Ledger) ~= released_pin then return false end
    if not later_after_release(t) then return false end

    local split_file = t.fixture("dispatch_fixtures")
    split_file.split()
    split_file.c.Dispatch.Record = split_file.single_file .. "#helper-c"
    local rejected = split_file.turn()
    local blocked = rejected.Handoff
    if rejected.Reconcile or not blocked or #blocked.Ready ~= 0
        or #t.api.sorted_keys(blocked.Ledger) ~= 0 or #t.api.sorted_keys(blocked.Status) ~= 0
        or blocked.Held.A ~= "dispatch-record-conflict" or blocked.Held.C ~= "dispatch-record-conflict"
        or rejected.Plan.ByOwner.one ~= "A" or rejected.Plan.ByHelper.one[1] ~= "C" then return false end
    split_file.c.Dispatch.Record = split_file.bundle_file .. "#helper-c"
    local corrected = split_file.turn().Handoff.Ready
    if #corrected ~= 1 or #corrected[1].Slices ~= 2 or corrected[1].File ~= split_file.bundle_file then
        return false
    end

    local f = t.fixture("dispatch_fixtures")
    f.split()
    local handoff = f.turn().Handoff
    if #handoff.Ready ~= 1 then return false end
    local envelope = handoff.Ready[1]
    local a, c = envelope.Slices[1], envelope.Slices[2]
    if #t.api.sorted_keys(f.delivery.Ledger) ~= 0 or #f.review.Claims ~= 0 then return false end
    f.delivery.Ledger = t.api.clone(handoff.Ledger)
    local persisted_pin = t.api.fingerprint(f.delivery.Ledger)
    local resolved = f.lookup(envelope.Thread, envelope.Envelope)
    local replay = f.turn().Handoff
    if not resolved or resolved.File ~= f.bundle_file or #resolved.Slices ~= 2
        or #replay.Ready ~= 0 or t.api.fingerprint(replay.Ledger) ~= persisted_pin then return false end
    local anchors = {}
    for _, slice in ipairs(resolved.Slices) do anchors[slice.Id] = slice.Anchor or false end
    if anchors.A ~= false or anchors.C ~= "helper-c" then return false end

    -- Re-pin a legacy mixed-file envelope so refusal comes from the
    -- record boundary, rather than a broken attempt or envelope hash.
    local mixed_ledger = t.api.clone(f.delivery.Ledger)
    local foreign = mixed_ledger[c.Attempt]
    mixed_ledger[c.Attempt] = nil
    foreign.Work.Record = f.single_file .. "#helper-c"
    mixed_ledger[t.api.fingerprint(foreign.Work)] = foreign
    local mixed_pin = t.api.fingerprint(t.api.sorted_keys(mixed_ledger))
    for _, item in pairs(mixed_ledger) do item.Envelope = mixed_pin end
    local legacy, reason = f.lookup(envelope.Thread, mixed_pin, mixed_ledger)
    if legacy or reason ~= "lookup-record" then return false end

    return envelope.File == f.bundle_file and envelope.Owner == "one" and envelope.Thread == "thread-1" and #envelope.Slices == 2
        and a.Work.Id == "A" and a.Work.Helper == false and c.Work.Id == "C" and c.Work.Helper == true
        and a.Work.Assignment == "AC" and c.Work.Parent == "one" and a.Attempt ~= c.Attempt
        and a.IntegrationOwner == "one" and c.IntegrationOwner == "one"
        and a.Work.InputPin == t.scope and c.Work.WritePaths[1] == "src/c.rs"
        and a.Work.Owner == "one" and c.Work.Owner == "one" and a.Work.Parent == "one"
        and a.Work.WritePaths[1] == "src/a.rs" and c.Work.InputPin == t.other
        and a.Work.Objective == "Update A" and c.Work.Objective == "Update C"
        and c.Work.Record == f.c.Dispatch.Record and c.Work.Reviewer == "reader"
        and c.Work.Stop == "release source" and #c.Work.Requires == 0
        and envelope.Message == "Read"
        and handoff.Status[a.Attempt] == "READY" and handoff.Status[c.Attempt] == "READY"
end
