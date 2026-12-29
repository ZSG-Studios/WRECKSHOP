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
    return saved.Checkpoint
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
    local n = request.Revision
    assert(api.is_int(n) and n >= 0 and n < 2147483647, "Expected schedule revision")
    local nextfile = record(n + 1)
    assert(not os.exists(nextfile) and not os.islink(nextfile), "Stale revision, reconcile before continuing")
    local ledger, parent, saved = nil, "initial", {}
    assert(request.Previous == nil, "Only the saved schedule may supply a checkpoint")
    assert(continuous(n, os.files(path.join(dir, "MAIN-delivery-*.json"))), "Reconcile missing or later records")
    if n == 0 then
        assert(request.Parent == "initial" and request.Fresh == true,
               "Recover the existing delivery history")
    else
        for i = 1, n do
            assert(os.isfile(record(i)) and not os.islink(record(i)), "Incomplete schedule history")
        end
        saved = data.read(record(n))
        parent = api.fingerprint(saved)
        assert(parent == request.Parent and saved.Revision == n and saved.Stage == stage
               and saved.Root == root and api.is_object(saved.Ledger), "Schedule history mismatch")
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
    local snapshot = {Root=root, Stage=stage, Revision=n+1, Parent=parent,
                      Input=digest, Ledger=ledger, Checkpoint=response.Checkpoint or saved.Checkpoint,
                      ObservedEvents=response.ObservedEvents or saved.ObservedEvents,
                      Rechecks=response.Rechecks or saved.Rechecks}
    local pin = api.fingerprint(snapshot)
    assert(hash.sha256(file) == digest, "Scheduling input changed")
    data.write(nextfile, snapshot)
    assert(api.fingerprint(data.read(nextfile)) == pin, "Delivery record did not round trip")
    print("%s", json.encode({Revision=n+1, Parent=pin, Result=response}, {pure=true, orderkeys=true}))
end
