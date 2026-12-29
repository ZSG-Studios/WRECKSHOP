-- Passive scheduling for one authorized MAIN turn. No event loop or delivery authority.
-- Load with import("queue_handoff", {rootdir = <absolute scheduling directory>,
-- anonymous = true}).create(root). Supply reviewed facts to api.turn after real
-- changes and before an authorized wait. Preserve claims until actual release.
--
-- api.turn requires a Parallel decision on each Work row, with original
-- Assignment and accountable Parent. Use Mode="slice" and distinct Deliverable
-- values on at least two independent rows, or Mode="atomic"/"serial" and a
-- reviewed Reason and Recheck event on one row. Supply cumulative Events.
-- Set review.BatchId to the unique stage and batch identity. Each reviewed
-- Batch record carries {Assignment, BatchId, Inputs, ScheduledPin, PickupPin}.
-- Freeze BatchId and Inputs (work ID -> InputPin) with the evidence. Never
-- regenerate them from changed work. Include blocked originals, using {}
-- for Inputs when no slices exist. Pins identify evidence of concurrent
-- scheduling and actual concurrent pickup. False means verified absence,
-- omission means unknown. Neither a seat nor a claim supplies this evidence.
-- Read Assignments, Unidentified, Rechecks and Coverage alongside Deferred
-- and Plan. Preserve Rechecks and ObservedEvents on every handoff, including
-- a proposal with no Checkpoint. Merge these into verified cumulative Events
-- on recovery. Never copy historical events into the current Released list.
-- Omit previous on upgrade. Reconcile claims before using the new format.
--
-- MAIN uses api.turn with exact role keys from the Codex role directory.
-- A unique match in the active Codex or Workflow roster is necessary for
-- an accountable parent, primary or supervisor. Check the actual thread,
-- authority and free capacity separately. Resolve parent-unresolved with
-- an eligible permanent coordinator, retaining old claims until release.
-- Lower-level plan and dispatch functions do not perform roster intake.
-- With reviewed Delivery authority, api.turn also returns Handoff.Ready
-- addressed to exact roster threads. Persist Handoff.Ledger before an
-- active MAIN turn delivers once per parent. Record each observed outcome
-- through api.observe_delivery(ledger, event). See README.md in this folder.
-- Without Delivery this remains a proposal only. Nothing here sends a chat.
local json = import("core.base.json", {anonymous = true})

local function sorted_keys(values)
    local keys = {}
    for key in pairs(values) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

local function is_int(n)
    return type(n) == "number" and n == math.floor(n) and math.abs(n) <= 9007199254740991
end

local function is_list(values)
    if type(values) ~= "table" or values == json.purenull then return false end
    local count = 0
    for index in pairs(values) do
        if not is_int(index) or index < 1 or index > #values then return false end
        count = count + 1
    end
    return count == #values
end

local function is_pin(value)
    return type(value) == "string" and #value == 64 and not value:find("[^0-9A-F]")
end

function create(root)
    if type(root) ~= "string" or not path.is_absolute(root) then raise("Expected absolute project root") end
    local base = path.join(root, "tools", "pipeline")
    local dir = path.join(base, "domains", "scheduling")
    local data = import("core.data", {rootdir = base, anonymous = true})
    local registry = import("core.registry", {rootdir = base, anonymous = true})
    local bytes = import("core.base.bytes", {anonymous = true})
    local api = {root = root, clone = registry.copy, sorted_keys = sorted_keys,
                 array = data.array, is_array = data.is_array, is_object = data.is_object,
                 is_list = is_list, is_int = is_int, is_pin = is_pin}
    function api.pin(text)
        if type(text) ~= "string" then raise("Expected handoff text") end
        -- Xmake treats string arguments as filenames. Hash the actual UTF-8 bytes.
        -- The zero-length digest is defined even on hosts that reject an empty buffer.
        if #text == 0 then return "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855" end
        return hash.sha256(bytes(text)):upper()
    end
    function api.fingerprint(facts)
        return api.pin(json.encode(facts, {pure = true, orderkeys = true}))
    end
    for _, name in ipairs({"view", "planner", "intake", "handoff"}) do
        if not os.isfile(path.join(dir, name .. ".lua")) then raise("Missing scheduling module %s", name) end
        import(name, {rootdir = dir, anonymous = true}).install(api)
    end
    return api
end
