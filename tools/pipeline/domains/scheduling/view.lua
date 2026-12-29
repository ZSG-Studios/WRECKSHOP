-- The first stage heading is current. History may be complete, but is never active.
local function valid_timestamp(stamp)
    local date, time = stamp:match("^(%d%d%d%d%-%d%d%-%d%d) (.+)$")
    if not date then return false end
    if #time == 5 then time = time .. ":00" end
    local hour, minute, second = time:match("^(%d%d):(%d%d):(%d%d)$")
    if not hour or tonumber(hour) > 23 or tonumber(minute) > 59 or tonumber(second) > 59 then return false end
    local year, month, day = tonumber(date:sub(1,4)), tonumber(date:sub(6,7)), tonumber(date:sub(9,10))
    local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
    local lengths = {31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
    return year > 0 and lengths[month] ~= nil and day >= 1 and day <= lengths[month]
end

local function assignment(api, line, stage, products)
    local stamp, id, body = line:match("^(%d%d%d%d%-%d%d%-%d%d %d%d:%d%d) UTC · (S%d+%-[A-Z0-9%-]+) · (.+)$")
    if not stamp then
        stamp, id, body = line:match("^(%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d) UTC · (S%d+%-[A-Z0-9%-]+) · (.+)$")
    end
    if not id or not id:match("^S" .. stage .. "%-") then return end
    -- false is a known invalid assignment, distinct from a missing key.
    if products[id] ~= nil then products[id] = false; return end
    local owner = body:match("^(.-) READY%. ")
    if owner and owner:find("%S") and valid_timestamp(stamp) then
        products[id] = {Owner = owner, Pin = api.pin(line)}
    else
        products[id] = false
    end
end

local function sorted_facts(api, facts)
    local copy = api.clone(facts == nil and {} or facts)
    if not api.is_list(copy) then raise("Expected a list of routing facts") end
    for _, fact in ipairs(copy) do
        if type(fact) ~= "string" then raise("Expected a routing fact string") end
    end
    table.sort(copy)
    return copy
end

function install(api)
    -- A restored snapshot can contain an explicit invalid row (false), but
    -- never an untyped value that could be mistaken for an assignment.
    function api.valid_products(products, stage)
        if not api.is_object(products) or not api.is_int(stage) or stage < 1 then return false end
        for name, row in pairs(products) do
            if not name:match("^S" .. stage .. "%-[A-Z0-9%-]+$") then return false end
            if row ~= false and (not api.is_object(row) or type(row.Owner) ~= "string"
                or not row.Owner:find("%S") or not api.is_pin(row.Pin)) then return false end
        end
        return true
    end

    function api.view(queue, stage, roster, owners, releases)
        if stage == nil then stage = 1 end
        if not api.is_int(stage) or stage < 1 or type(queue) ~= "string" then raise("Invalid queue or stage") end
        local current, active, part
        local sections, reservations, assignments = 0, 0, 0
        local workflow, products = {}, {}
        for raw in (queue .. "\n"):gmatch("([^\n]*)\n") do
            local line = raw:gsub("\r$", "")
            if line:match("^## ") then
                local number = line:match("^## Stage (%d+) · ") or line:match("^## Stage (%d+)$")
                if not current and number then current = tonumber(number) end
                active, part = number == tostring(stage), nil
                if active then sections = sections + 1 end
            elseif active and line:match("^### ") then
                part = nil
                if line == "### Stage " .. stage .. " workflow reservations" then
                    reservations, part = reservations + 1, "workflow"
                elseif line == "### Stage " .. stage .. " assignments" then
                    assignments, part = assignments + 1, "product"
                end
            elseif active and part and line:find("%S") then
                if part == "workflow" then workflow[#workflow + 1] = line
                else assignment(api, line, stage, products) end
            end
        end
        return {
            Valid = sections == 1 and reservations == 1 and assignments == 1,
            Stage = stage, CurrentStage = current, WorkflowRows = workflow, Products = products,
            Workflow = api.pin(table.concat(workflow, "\n")),
            Routing = api.fingerprint({Roster = api.pin(roster == nil and "" or roster), Owners = sorted_facts(api, owners),
                                       Releases = sorted_facts(api, releases)})
        }
    end

    function api.compare(previous, current)
        if not api.is_object(previous) or not api.is_object(current) or previous.Valid ~= true or current.Valid ~= true
            or previous.Stage ~= current.Stage or previous.CurrentStage ~= current.CurrentStage
            or not api.valid_products(previous.Products, previous.Stage)
            or not api.valid_products(current.Products, current.Stage) then
            return {Reconcile = true, WorkflowChanged = true, Tasks = {}, Rebalance = true}
        end
        local all, changed = {}, {}
        for id in pairs(previous.Products) do all[id] = true end
        for id in pairs(current.Products) do all[id] = true end
        for _, id in ipairs(api.sorted_keys(all)) do
            local a, b = previous.Products[id], current.Products[id]
            if (a and a.Pin) ~= (b and b.Pin) then changed[#changed + 1] = id end
        end
        local workflow = previous.Workflow ~= current.Workflow
        return {Reconcile = false, WorkflowChanged = workflow, Tasks = changed,
                Rebalance = workflow or #changed > 0 or not previous.Routing or previous.Routing ~= current.Routing}
    end
end
