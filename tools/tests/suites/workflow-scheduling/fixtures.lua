-- All observations are synthetic. No case needs a project session or live queue.
local queue = [[## Stage 7 · Example
### Stage 7 workflow reservations
23:59 UTC Original reservation
### Stage 7 assignments
2001-01-02 00:00 UTC · S7-B · Producer READY. Authorized continuation.
2001-01-01 23:58:00 UTC · S7-A · Producer READY. Original.
2001-01-01 23:58:30 UTC · S7-C · Waiting Owner READY. Needs original.
### Stage 7 activity
2001-01-01 23:59:00 UTC · S7-C · Wrong READY. Narrative.
## Stage 6 · History
### Stage 7 assignments
2001-01-01 23:58:00 UTC · S7-A · Wrong READY. Historical.]]

local new_stage = [[## Stage 8 · Current
### Stage 8 workflow reservations
00:02 UTC Current reservation
### Stage 8 assignments
2001-01-02 00:02 UTC · S8-A · Producer READY. New stage.]]

local function sample(t)
    local a = t.view.Products["S7-A"].Pin
    local b = t.view.Products["S7-B"].Pin
    local c = t.view.Products["S7-C"].Pin
    return {
        Control = "allowed", Claim = "free", OtherGates = "verified",
        Original = {
            Id = "S7-A", Owner = "Producer", Assignment = a, Scope = t.scope,
            Delivery = "one", Pickup = "one", DeliveryState = "once",
            State = "held-before-command", Invoked = 0, Failure = t.failure
        },
        Successor = {
            Id = "S7-B", Owner = "Producer", Assignment = b, Scope = t.scope,
            Delivery = "two", Pickup = "two", DeliveryState = "once",
            State = "passed-released", Exact = true, Receipt = t.receipt
        },
        Waiter = {
            Id = "S7-C", Owner = "Waiting Owner", Assignment = c, Expected = t.scope,
            Delivery = "three", Pickup = "three", DeliveryState = "once",
            State = "waiting", On = "S7-A", Inputs = t.waiterPin
        },
        Authority = {
            By = "MAIN", Explicit = true, From = "S7-A", To = "S7-B", For = "S7-C",
            Scope = t.scope, WaiterInputs = t.waiterPin, Workflow = t.view.Workflow,
            Assignment = b, OriginalAssignment = a, WaiterAssignment = c
        },
        Review = {
            By = "MAIN", Verified = true, Task = "S7-B", Failure = t.failure,
            Receipt = t.receipt, Scope = t.scope
        }
    }
end

local function refuses(action, expected)
    local refusal
    try {
        action,
        catch {function (err)
            -- Xmake can add a source location and a diagnostic stack trace.
            local first = tostring(err):match("^[^\r\n]*")
            refusal = first:gsub("^.-:%d+: ", "")
        end}
    }
    return refusal == expected
end

function create(api, load_fixture)
    local t = {
        api = api, queue = queue, newStage = new_stage, view = api.view(queue, 7), ledger = {},
        failure = "E0C0E4C63BE15E4BA40E09567092CAA7287E8D845653C43ECAB0533941ED10CF",
        firstUtc = "2001-01-01T23:59:00Z", refuses = refuses,
        scope = string.rep("A", 64), waiterPin = string.rep("B", 64),
        receipt = string.rep("C", 64), other = string.rep("D", 64)
    }
    t.expectedKey = api.pin(table.concat({"S7-C", "Waiting Owner", t.waiterPin, "S7-A", t.scope}, "\n"))
    t.acknowledged = {[t.expectedKey] = true}
    function t.sample() return sample(t) end
    function t.fixture(name) return load_fixture(name).create(t) end
    function t.reason(reason, event, view, seen)
        local result = api.resolve(view, event, seen)
        if result.Reason ~= reason or result.Failure ~= event.Original.Failure then return false end
        if reason == "already-reviewed" then return result.Key == t.expectedKey end
        return result.Key == nil
    end
    function t.replace(text, before, after)
        local first, last = text:find(before, 1, true)
        if not first then raise("Missing fixture text") end
        return text:sub(1, first - 1) .. after .. text:sub(last + 1)
    end
    function t.extra()
        return t.replace(queue, "### Stage 7 activity",
            "2001-01-02 00:01 UTC · S7-D · Extra READY. Other work.\n### Stage 7 activity")
    end
    function t.changed()
        return api.view(t.replace(t.extra(), "23:59 UTC", "00:01 UTC New reservation\n23:59 UTC"), 7)
    end
    function t.duplicate()
        return t.replace(queue, "### Stage 7 activity",
            "2001-01-02 00:02 UTC · S7-B · Other READY. Duplicate.\n### Stage 7 activity")
    end
    function t.initial()
        return api.view(queue, 7, "original", {"A busy", "B free"}, {"writer held"})
    end
    return t
end
