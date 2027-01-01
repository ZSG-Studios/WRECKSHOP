-- One MAIN writer. Persist the result before exposing new envelopes to the
-- active turn. Never replay saved messages or execute strings from a review.
local handoff = import("queue_handoff", {rootdir=os.scriptdir(), anonymous=true})
local json = import("core.base.json", {anonymous=true})

-- No external effects. Check the entire revision sequence, even if a
-- missing intermediate file leaves the requested successor available.
function continuous(n, revisions)
    if #revisions ~= n then return false end
    local seen = {}
    for _, file in ipairs(revisions) do seen[path.filename(file)] = true end
    for i = 1, n do
        if not seen["MAIN-delivery-" .. tostring(i) .. ".json"] then return false end
    end
    return true
end

function publish(api, data, file, snapshot)
    -- Recovery counts only the numbered records. An interrupted write
    -- retains its private temporary file without consuming a revision.
    local pending = file .. "." .. hash.uuid4() .. ".pending"
    local pin = api.fingerprint(snapshot)
    data.write(pending, snapshot)
    assert(api.fingerprint(data.read(pending)) == pin, "Delivery record did not round trip")
    assert(not os.exists(file) and not os.islink(file), "Stale revision, reconcile before continuing")
    os.mv(pending, file)
    assert(api.fingerprint(data.read(file)) == pin, "Published delivery record changed")
    return pin
end

function restore(api, review, saved)
    assert(api.is_array(review.Events), "Supply verified cumulative events")
    local events = {}
    for _, event in ipairs(review.Events) do events[event] = true end
    for _, event in ipairs(saved.ObservedEvents or {}) do events[event] = true end
    for _, event in pairs(saved.Rechecks or {}) do events[event] = true end
    review.Events = api.array(api.sorted_keys(events))
    if saved.Ledger then
        assert(review.Delivery.Ledger == nil, "Stored history cannot be replaced")
        review.Delivery.Ledger = saved.Ledger
    end
    local checkpoint = api.clone(saved.Checkpoint)
    if saved.Ledger and checkpoint and api.is_object(checkpoint.DeliveryHistory) then
        for attempt, entry in pairs(checkpoint.DeliveryHistory) do
            -- Older stored revisions bind the ledger and checkpoint together
            -- through the record's parent digest.
            if api.is_object(entry) and entry.Envelope == nil and api.is_object(saved.Ledger[attempt]) then
                entry.Envelope = saved.Ledger[attempt].Envelope
            end
        end
    end
    return checkpoint
end

function recovery(api, request, ledger, revision, parent)
    local result = {Revision=revision, Parent=parent}
    if request.Thread == nil then
        assert(request.Lookup == nil, "Recovery lookup requires a target thread")
        return result
    end
    assert(type(request.Thread) == "string" and request.Thread:find("%S"),
           "Expected an exact recovery target thread")
    assert(request.Lookup == nil or (type(request.Lookup) == "string" and request.Lookup:find("%S")),
           "Expected a recovery lookup key")
    local delivery = import("delivery", {rootdir=path.join(api.root, "tools", "pipeline", "domains", "scheduling"),
                                         anonymous=true})
    assert(type(delivery.lookup) == "function", "Assignment recovery reader unavailable")
    result.Assignments = assert(delivery.lookup(api, ledger, request.Thread, request.Lookup),
                                "No unique active assignment for this recovery lookup")
    return result
end

function run(root, request, file, digest)
    local api = handoff.create(root)
    local data = import("core.data", {rootdir=path.join(root, "tools", "pipeline"), anonymous=true})
    local stage = request.Stage
    assert(api.is_int(stage) and stage == 1, "Expected an active Stage One request")
    local dir = root
    for _, part in ipairs({".data", "team", "Execution", "S1"}) do
        dir = path.join(dir, part)
        assert(os.isdir(dir) and not os.islink(dir), "Missing or linked MAIN schedule directory")
    end
    local function record(n)
        return path.join(dir, "MAIN-delivery-" .. tostring(n) .. ".json")
    end
    local revisions = os.files(path.join(dir, "MAIN-delivery-*.json"))
    local recover = request.Recover == true
    if recover then
        for key in pairs(request) do
            assert(key == "Stage" or key == "Recover" or key == "Thread" or key == "Lookup",
                   "Recovery is read-only")
        end
        assert(#revisions > 0, "No delivery history to recover")
    end
    local n = recover and #revisions or request.Revision
    assert(api.is_int(n) and n >= 0 and n < 2147483647, "Expected schedule revision")
    local nextfile = record(n + 1)
    assert(not os.exists(nextfile) and not os.islink(nextfile), "Stale revision, reconcile before continuing")
    local ledger, parent, saved = nil, "initial", {}
    assert(request.Previous == nil, "Only the saved schedule may supply a checkpoint")
    assert(continuous(n, revisions), "Reconcile missing or later records")
    if n == 0 then
        assert(request.Parent == "initial" and request.Fresh == true,
               "Recover the existing delivery history")
    else
        -- A complete set of filenames can still contain records from a
        -- different history. Follow the stored links from the first import.
        for i = 1, n do
            assert(os.isfile(record(i)) and not os.islink(record(i)), "Incomplete schedule history")
            saved = data.read(record(i))
            assert(api.is_object(saved) and saved.Parent == parent and saved.Revision == i
                   and saved.Stage == stage and saved.Root == root and api.is_object(saved.Ledger)
                   and api.is_array(saved.ObservedEvents) and api.is_object(saved.Rechecks),
                   "Schedule history mismatch")
            parent = api.fingerprint(saved)
        end
        if recover then
            local response = recovery(api, request, saved.Ledger, n, parent)
            assert(hash.sha256(file) == digest, "Scheduling input changed")
            print("%s", json.encode(response, {pure=true, orderkeys=true}))
            return
        end
        assert(parent == request.Parent and request.Fresh ~= true, "Schedule history mismatch")
        ledger = saved.Ledger
    end
    local response
    if request.Event ~= nil then
        assert(ledger and request.Review == nil, "Observe one existing attempt at a time")
        ledger = assert(api.observe_delivery(ledger, request.Event), "Invalid delivery observation")
        response = {Observed=true}
    else
        local review = request.Review
        assert(api.is_object(review) and review.Stage == stage and api.is_object(review.Delivery),
               "Expected reviewed delivery facts")
        local checkpoint = restore(api, review, saved)
        response = api.turn(review, checkpoint)
        assert(response and response.Reconcile == false and response.Handoff,
               "Reconcile live queue, roster, assignments and delivery authority")
        ledger = response.Handoff.Ledger
    end
    -- An observation extends the ledger only. A review with new proposals
    -- deliberately has no settled checkpoint, even if an older turn did.
    local checkpoint = response.Checkpoint
    if response.Observed then checkpoint = saved.Checkpoint end
    local snapshot = {Root=root, Stage=stage, Revision=n+1, Parent=parent,
                      Input=digest, Ledger=ledger, Checkpoint=checkpoint,
                      ObservedEvents=response.ObservedEvents or saved.ObservedEvents,
                      Rechecks=response.Rechecks or saved.Rechecks}
    assert(hash.sha256(file) == digest, "Scheduling input changed")
    local pin = publish(api, data, nextfile, snapshot)
    print("%s", json.encode({Revision=n+1, Parent=pin, Result=response}, {pure=true, orderkeys=true}))
end
