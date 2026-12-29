-- Work remains flat: the original assignment groups independently claimable
-- rows. Parent identifies the accountable integrator, never a grant of seats.
local function text(value)
    return type(value) == "string" and value ~= "" and not value:find("^%s")
        and not value:find("%s$") and not value:find("%c")
end

local function assess_group(api, rows, writes, events, consumed, history_known)
    local first = rows[1]
    local decision = first.Parallel
    local group = {
        Assignment = decision.Assignment, Rows = {}, Inputs = {}, Hold = "parallel-invalid"
    }
    local accountable = false
    for _, row in ipairs(rows) do
        group.Rows[#group.Rows + 1] = row.Id
        group.Inputs[row.Id] = row.InputPin
        for _, owner in ipairs(row.EligibleOwners) do
            if owner == decision.Parent then accountable = true end
        end
    end
    table.sort(group.Rows)
    if not text(decision.Parent) or not accountable then return group end
    group.Parent = decision.Parent
    if decision.Mode == "atomic" or decision.Mode == "serial" then
        if #rows ~= 1 or not text(decision.Reason) or not text(decision.Recheck)
            or decision.Deliverable ~= nil then return group end
        group.Mode, group.Reason, group.Recheck = decision.Mode, decision.Reason, decision.Recheck
        -- A consumed trigger cannot justify a fresh offer. The parent must
        -- supply a split or a newly reviewed exception with its next trigger.
        if consumed == decision.Recheck or events[decision.Recheck] then
            group.Hold = "parallel-recheck"
        elseif not history_known then
            group.Hold = "parallel-required"
        else
            group.Hold = nil
        end
        return group
    end
    if decision.Mode ~= "slice" then return group end
    if #rows < 2 then group.Hold = "parallel-required"; return group end

    local labels, files, deliverables = {}, {}, {}
    for _, row in ipairs(rows) do
        local part = row.Parallel
        if not api.is_object(part) or part.Assignment ~= group.Assignment
            or part.Parent ~= group.Parent or part.Mode ~= "slice"
            or part.Reason ~= nil or part.Recheck ~= nil
            or not text(part.Deliverable) or labels[part.Deliverable:lower()] then return group end
        labels[part.Deliverable:lower()] = true
        deliverables[row.Id] = part.Deliverable
        for file in pairs(writes[row.Id]) do
            if files[file] then return group end
            files[file] = true
        end
    end
    group.Mode, group.Deliverables, group.Hold = "slice", deliverables, nil
    return group
end

function assess(api, review, writes, previous, members)
    local events, indexed, groups, holds, unidentified = {}, {}, {}, {}, {}
    -- Keep older triggers after a replacement decision or a settled turn
    -- without this assignment. History never satisfies a current prerequisite.
    if previous then
        for _, event in ipairs(previous.ObservedEvents) do events[event] = true end
        for _, event in pairs(previous.Rechecks) do events[event] = true end
    end
    for _, event in ipairs(review.Events or {}) do events[event] = true end
    for _, release in ipairs(review.Released) do events[release] = true end
    local consumed = previous and api.clone(previous.Rechecks) or {}
    for _, row in ipairs(review.Work) do
        local part = row.Parallel
        if api.is_object(part) and text(part.Assignment) then
            local key = part.Assignment:lower()
            local rows = indexed[key] or {}
            rows[#rows + 1] = row
            indexed[key] = rows
        else
            -- A row ID need not be an original assignment ID. Do not merge
            -- missing decisions with an unrelated group of the same name.
            holds[row.Id] = part == nil and "parallel-required" or "parallel-invalid"
            unidentified[row.Id] = holds[row.Id]
        end
    end
    for key, rows in pairs(indexed) do
        local group = assess_group(api, rows, writes, events, consumed[key], review.Events ~= nil)
        -- A retired integrator cannot inherit or release a reservation.
        -- Existing claims stay protected while MAIN reconciles this group.
        if not group.Hold and not members[group.Parent] then group.Hold = "parent-unresolved" end
        groups[key] = group
        if not group.Hold then consumed[key] = nil
        elseif group.Hold == "parallel-recheck" then consumed[key] = group.Recheck end
        if group.Hold then
            for _, id in ipairs(group.Rows) do holds[id] = group.Hold end
        end
    end
    return groups, holds, unidentified, consumed, api.array(api.sorted_keys(events))
end
