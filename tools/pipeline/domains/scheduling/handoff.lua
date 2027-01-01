-- Advisory lookups only. The caller owns acknowledgements and release decisions.
local function record(value)
    if type(value) == "table" then return value end
end

local function matches_assignment(products, item)
    if type(item.Id) ~= "string" or not item.Id:match("^S%d+%-[A-Z0-9%-]+$") then return false end
    local row = record(products[item.Id])
    return row and type(item.Owner) == "string" and item.Owner == row.Owner
        and type(item.Assignment) == "string" and item.Assignment == row.Pin
end

local function picked_up(item)
    return type(item.Delivery) == "string" and item.Delivery:find("%S")
        and item.Delivery == item.Pickup and item.DeliveryState == "once"
end

local function resolve(api, view, event, seen)
    event = record(event) or {}
    local old, new, wait = record(event.Original), record(event.Successor), record(event.Waiter)
    local auth, review = record(event.Authority), record(event.Review)
    local function answer(reason, key)
        return {Reason = reason, Key = key, Owner = wait and wait.Owner,
                Task = wait and wait.Id, Failure = old and old.Failure}
    end

    if not api.is_object(seen) or not record(view) or view.Valid ~= true
        or not api.is_pin(view.Workflow) or not api.is_pin(view.Routing)
        or not api.valid_products(view.Products, view.Stage) or view.CurrentStage ~= view.Stage then
        return answer("incomplete-view")
    end
    if event.Control ~= "allowed" then return answer("stop") end
    if event.Claim ~= "free" then return answer("claimed-or-unknown") end
    if not wait or wait.State ~= "waiting" then return answer("owner-not-waiting") end
    if not old or not new or not auth or not review then return answer("missing-evidence") end
    for _, item in ipairs({old, new, wait}) do
        if not matches_assignment(view.Products, item) then return answer("assignment-or-owner") end
    end
    if old.State ~= "held-before-command" or old.Invoked ~= 0 or not api.is_pin(old.Failure) then
        return answer("retain-failure")
    end
    if old.Id == new.Id or old.Owner ~= new.Owner or wait.Id == old.Id or wait.Id == new.Id
        or wait.On ~= old.Id or auth.By ~= "MAIN" or auth.From ~= old.Id or auth.To ~= new.Id
        or auth.For ~= wait.Id or auth.Assignment ~= new.Assignment
        or auth.OriginalAssignment ~= old.Assignment or auth.WaiterAssignment ~= wait.Assignment
        or auth.Workflow ~= view.Workflow or auth.Explicit ~= true then
        return answer("authority")
    end
    -- The scope binds revision, files, role, image, cases and command.
    if not api.is_pin(old.Scope) or new.Scope ~= old.Scope or auth.Scope ~= old.Scope
        or wait.Expected ~= old.Scope or review.Scope ~= old.Scope
        or not api.is_pin(wait.Inputs) or wait.Inputs ~= auth.WaiterInputs then
        return answer("scope")
    end
    if not picked_up(old) or not picked_up(new) or not picked_up(wait)
        or old.Delivery:lower() == new.Delivery:lower() or wait.Delivery:lower() == old.Delivery:lower()
        or wait.Delivery:lower() == new.Delivery:lower() then
        return answer("pickup-or-duplicate")
    end
    if new.State ~= "passed-released" or not api.is_pin(new.Receipt) or new.Exact ~= true then
        return answer("no-positive-release")
    end
    if review.By ~= "MAIN" or review.Task ~= new.Id or review.Receipt ~= new.Receipt
        or review.Failure ~= old.Failure or review.Verified ~= true then
        return answer("unreviewed")
    end
    if event.OtherGates ~= "verified" then return answer("other-prerequisites") end
    -- Check every guard before suppressing a repeat of the same waiting work.
    local key = api.pin(table.concat({wait.Id, wait.Owner, wait.Inputs, old.Id, old.Scope}, "\n"))
    return answer(seen[key] and "already-reviewed" or "recheck-existing-owner", key)
end

-- Accept only a top-level MAIN declaration, with an optional UTC timestamp.
local function declaration(line, generation)
    if line:sub(1, 5) ~= "MAIN " then
        local timed = line:gsub("^%d%d%d%d%-%d%d%-%d%d ", "")
        local body = timed:match("^%d%d:%d%d:%d%d UTC (.*)$") or timed:match("^%d%d:%d%d UTC (.*)$")
        if not body then return nil end
        line = body:gsub("^· ", "")
    end
    local prefix = "MAIN " .. generation .. " SOURCE "
    if line:sub(1, #prefix) == prefix then return line:sub(#prefix + 1) end
end

local function terminal_for(body, producer)
    local text = body:match("^RELEASED%. (.*)$") or body:match("^RELEASED · (.*)$")
    if not text then return false end
    text = text:gsub("^actual last consumer ", "")
    local owner, state = text:match("^(%S+) ([%w_]+)")
    local short = producer:match("%-([A-Z]+%d+)$")
    return (owner == producer or owner == short) and (state == "terminal" or state == "launcher")
end

local function source_release(api, view, stage, generation, producer, evidence)
    local answer = {State = "reconcile", Reason = "section", Producer = producer, ProductVerdict = "unknown"}
    if not record(view) or view.Valid ~= true or not api.is_int(stage) or stage < 1
        or view.Stage ~= stage or view.CurrentStage ~= stage
        or type(generation) ~= "string" or not generation:match("^[A-Z]+[1-9]%d*$")
        or type(producer) ~= "string" or not producer:match("^S" .. stage .. "%-[A-Z]+%d+$")
        or not api.is_list(view.WorkflowRows) or #view.WorkflowRows == 0 then
        return answer
    end
    for _, row in ipairs(view.WorkflowRows) do
        if type(row) ~= "string" then return answer end
    end
    if api.pin(table.concat(view.WorkflowRows, "\n")) ~= view.Workflow then return answer end

    local selected, body
    for _, row in ipairs(view.WorkflowRows) do
        local current = declaration(row, generation)
        if current then
            if selected then
                answer.Reason = "ambiguous-or-held"
                return answer
            end
            selected, body = row, current
        end
    end
    if not selected then
        answer.Reason = "missing"
        return answer
    end
    if body ~= "RELEASED" and not body:match("^RELEASED%.") and not body:match("^RELEASED ·") then
        answer.Reason = "ambiguous-or-held"
        return answer
    end
    answer.Row, answer.Pin, answer.Reason = selected, api.pin(selected), "terminal-evidence"
    if not record(evidence) or evidence.Stage ~= stage or evidence.Generation ~= generation
        or evidence.Producer ~= producer or evidence.RowPin ~= answer.Pin or not api.is_pin(evidence.RecordPin)
        or evidence.Terminal ~= true or evidence.Released ~= true or evidence.LastConsumer ~= true
        or not terminal_for(body, producer) then
        return answer
    end
    if (evidence.ProductVerdict ~= "failed" and evidence.ProductVerdict ~= "passed")
        or not api.is_int(evidence.LauncherExit)
        or (evidence.LauncherExit ~= 0 and evidence.ProductVerdict == "passed") then
        return answer
    end
    -- If the declaration gives an exit, require the entire value and every
    -- occurrence to agree with the terminal record, including on failure.
    for token in selected:gmatch("%f[%w_]rc=([^%s,;%)%]]*)") do
        local exit = token:gsub("%.$", "")
        if exit ~= tostring(evidence.LauncherExit) then return answer end
    end
    answer.ProductVerdict = evidence.ProductVerdict
    answer.State, answer.Reason = "release-recorded", "matched"
    return answer
end

-- One advisory decision for an observed gap. The operator owns the current
-- binding, authority, clock and durable handoff. This never sends or retries.
local function recovery_check(api, gap, seen)
    if not api.is_object(gap) or not api.is_object(seen) then return {Reason="unknown"} end
    for _, field in ipairs({"Role", "Thread", "Assignment"}) do
        if type(gap[field]) ~= "string" or not gap[field]:find("%S") then return {Reason="unknown"} end
    end
    if not api.is_pin(gap.Revision) or not api.is_int(gap.LastPass) or gap.LastPass < 0
        or not api.is_int(gap.Due) or gap.Due <= gap.LastPass or not api.is_int(gap.Now)
        or gap.Now < gap.Due then return {Reason="not-due-or-unknown"} end
    local key = api.fingerprint({gap.Role, gap.Assignment, gap.LastPass})
    local result = {Key=key, From=gap.Due, Through=gap.Now, Reason="pending", Wake=false}
    local pass = gap.Result
    if gap.AnyTurn == false then
        result.Reason = "uncovered"
    elseif api.is_object(pass) and pass.Role == gap.Role and pass.Thread == gap.Thread and pass.Assignment == gap.Assignment
        and pass.Revision == gap.Revision and api.is_pin(pass.ProofPin) and pass.Full == true
        and api.is_int(pass.At) and pass.At >= gap.Due and pass.At <= gap.Now then
        result.Reason, result.Through = "verified", pass.At
    elseif gap.Control ~= "allowed" or gap.AnyTurn ~= true or gap.Authorized ~= true then
        result.Reason = "held"
    elseif seen[key] ~= nil then
        result.Reason = seen[key] == "DENIED" and "denied" or "already-recorded"
    elseif gap.State == "idle" and gap.Reconciled == true then
        result.Reason, result.Wake = "idle", true
    end
    return result
end

function install(api)
    api.recovery_check = function(gap, seen)
        return recovery_check(api, gap, seen)
    end
    api.resolve = function(view, event, seen)
        return resolve(api, view, event, seen)
    end
    api.source_release = function(view, stage, generation, producer, evidence)
        return source_release(api, view, stage, generation, producer, evidence)
    end
end
