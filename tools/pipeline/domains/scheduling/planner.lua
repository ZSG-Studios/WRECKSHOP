-- A tentative match never claims a slice or grants permission to run it.
local function list(api, values)
    if values == nil then return {} end
    if not api.is_list(values) then raise("Expected a scheduling list") end
    return values
end

local function sorted(api, values)
    local copy = api.clone(list(api, values))
    table.sort(copy)
    return copy
end

local function allocation(api, slots, budget)
    local failure = budget == nil and "Invalid helper capacity" or "Invalid or overbooked helper allocation"
    if slots == nil then slots = {} end
    if budget == nil then budget = 0 end
    if not api.is_object(slots) or not api.is_int(budget) or budget < 0 or budget > 2147483647 then
        raise(failure)
    end
    local counts = {}
    for name, count in pairs(slots) do
        if type(name) ~= "string" or not name:find("%S") or counts[name:lower()] ~= nil or
            not api.is_int(count) or count < 0 or count > 2147483647 then
            raise(failure)
        end
        if count > budget then raise("Invalid or overbooked helper allocation") end
        budget = budget - count
        counts[name:lower()] = count
    end
    return counts
end

local function reviewed_work(api, work)
    local rows, seen = {}, {}
    for _, row in ipairs(list(api, work)) do
        local id = type(row) == "table" and type(row.Id) == "string" and row.Id:match("^%s*(.-)%s*$")
        if not id or id == "" or seen[id:lower()] then raise("Missing or duplicate work ID") end
        seen[id:lower()] = true
        rows[#rows + 1] = {
            Id = id, Owners = list(api, row.EligibleOwners), Helper = row.HelperEligible == true,
            Inputs = row.InputPin, Writes = sorted(api, row.WritePaths), Requires = sorted(api, row.Requires)
        }
    end
    table.sort(rows, function(a, b) return a.Id:lower() < b.Id:lower() end)
    return rows
end

local function match(rows, available, slots, supervisors)
    local roles, seats = {}, {}
    local function add_parent(name, only_helpers)
        if type(name) ~= "string" or not name:find("%S") then return end
        local key = name:lower()
        if roles[key] then
            if only_helpers and roles[key].primary then raise("Conflicting primary availability") end
            return
        end
        local role = {name = name, helpers = {}}
        roles[key] = role
        if not only_helpers then
            seats[#seats + 1] = role
            role.primary = #seats
        end
        for i = 1, math.min(slots[key] or 0, #rows) do
            seats[#seats + 1] = role
            role.helpers[i] = #seats
        end
    end
    for _, name in ipairs(available) do add_parent(name, false) end
    for _, name in ipairs(supervisors) do add_parent(name, true) end

    -- Keep the reviewed owner preference. Offer primary seats before helper seats.
    for _, row in ipairs(rows) do
        local choices, eligible, seen = {}, {}, {}
        for _, name in ipairs(row.Owners) do
            local role = type(name) == "string" and roles[name:lower()]
            if role and not seen[role] then
                seen[role] = true
                eligible[#eligible + 1] = role
                if role.primary then choices[#choices + 1] = role.primary end
            end
        end
        if row.Helper then
            for _, role in ipairs(eligible) do
                for _, seat in ipairs(role.helpers) do choices[#choices + 1] = seat end
            end
        end
        row.choices = choices
    end
    table.sort(rows, function(a, b)
        if a.Helper ~= b.Helper then return not a.Helper end
        if #a.choices ~= #b.choices then return #a.choices < #b.choices end
        return a.Id:lower() < b.Id:lower()
    end)

    -- Move a tentative assignment only if its previous work also gets a seat.
    local assigned = {}
    local function place(row, visited)
        for _, seat in ipairs(row.choices) do
            if not visited[seat] and not assigned[seat] then
                assigned[seat] = row
                return true
            end
        end
        for _, seat in ipairs(row.choices) do
            if not visited[seat] then
                visited[seat] = true
                if place(assigned[seat], visited) then
                    assigned[seat] = row
                    return true
                end
            end
        end
        return false
    end
    local plan = {ByOwner = {}, ByHelper = {}, Unmatched = {}}
    for _, row in ipairs(rows) do
        if not place(row, {}) then plan.Unmatched[#plan.Unmatched + 1] = row.Id end
    end
    for seat, role in ipairs(seats) do
        local row = assigned[seat]
        if row and seat == role.primary then
            plan.ByOwner[role.name] = row.Id
        elseif row then
            local tasks = plan.ByHelper[role.name] or {}
            tasks[#tasks + 1] = row.Id
            plan.ByHelper[role.name] = tasks
        end
    end
    return plan
end

function install(api)
    function api.plan(work, availableOwners, helperSlots, helperOnlyParents, freeHelpers)
        return match(reviewed_work(api, work), list(api, availableOwners),
            allocation(api, helperSlots, freeHelpers), list(api, helperOnlyParents))
    end

    function api.dispatch(args)
        local view = args.View
        if type(view) ~= "table" or view.Valid ~= true or not api.is_int(view.Stage) or
            view.CurrentStage ~= view.Stage then
            return {Reconcile = true}
        end
        local budget = args.FreeHelpers
        if budget == nil then budget = 0 end
        local slots = allocation(api, args.HelperSlots, budget)
        -- Validate even unused allocations. Withhold seats without changing
        -- the priority of work that actually requires a primary owner.
        if args.PrimaryOnly == true then slots = {} end
        local allocated = {}
        for _, key in ipairs(api.sorted_keys(slots)) do
            allocated[#allocated + 1] = {Parent = key, Count = slots[key]}
        end
        local rows = reviewed_work(api, args.Work)
        local available = sorted(api, args.AvailableOwners)
        local supervisors = sorted(api, args.HelperOnlyParents)
        local snapshot = api.clone(view)
        snapshot.Routing = api.fingerprint({
            Source = view.Routing, Ready = rows, Free = available, HelperOnly = supervisors,
            Capacity = budget, Allocation = allocated
        })
        local delta = {Reconcile = true, Rebalance = true}
        if args.Previous then delta = api.compare(args.Previous, snapshot) end
        local result = {Reconcile = delta.Reconcile, Snapshot = snapshot}
        if delta.Rebalance then result.Plan = match(rows, available, slots, supervisors) end
        return result
    end
end
