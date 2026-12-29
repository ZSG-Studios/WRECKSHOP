-- A reviewed batch is the only source of scheduling and pickup evidence.
-- A missing pin is unknown. Only an explicit false records verified absence.
local function inventory(api, batch)
    local records = {}
    if batch == nil then return records end
    if not api.is_array(batch) then return nil end
    for _, row in ipairs(batch) do
        if not api.is_object(row) then return nil end
        local id, scheduled, pickup = row.Assignment, row.ScheduledPin, row.PickupPin
        if type(id) ~= "string" or id == "" or id:find("^%s") or id:find("%s$") or id:find("%c")
            or records[id:lower()] then return nil end
        if scheduled ~= nil and scheduled ~= false and not api.is_pin(scheduled) then return nil end
        if pickup ~= nil and pickup ~= false and (not api.is_pin(pickup) or not api.is_pin(scheduled)) then
            return nil
        end
        records[id:lower()] = row
    end
    return records
end

-- Compare the frozen evidence scope with today's full set of slices. A
-- changed, added or removed input invalidates both kinds of credit, without
-- discarding the original assignment from the denominator.
local function current_evidence(api, batch_id, row, group)
    if type(batch_id) ~= "string" or batch_id == "" or batch_id:find("^%s") or batch_id:find("%s$")
        or batch_id:find("%c") or row.BatchId ~= batch_id or not api.is_object(row.Inputs) then return false end
    if not group then
        -- An inventory-only original may have verified absence, but cannot
        -- establish positive evidence against a missing set of work inputs.
        return not row.ScheduledPin and #api.sorted_keys(row.Inputs) == 0
    end
    if row.Assignment ~= group.Assignment then return false end
    for id, pin in pairs(group.Inputs) do
        if row.Inputs[id] ~= pin then return false end
    end
    for id in pairs(row.Inputs) do
        if not group.Inputs[id] then return false end
    end
    return true
end

function summarize(api, review, groups, plan, unidentified)
    local batch = review.Batch
    local records = inventory(api, batch)
    if not records then return nil end
    local result = {
        Total = 0, Split = 0, Exceptions = 0, Held = 0, Unassessed = 0, Proposed = 0, ProposedRows = 0,
        Scheduled = 0, PickedUp = 0, UnknownScheduled = 0, UnknownPickup = 0,
        Complete = batch ~= nil, TargetBasisPoints = 9999, UnknownRows = 0, Stale = 0
    }
    for _ in pairs(unidentified) do
        result.UnknownRows = result.UnknownRows + 1
        result.Complete = false
    end
    local proposed = {}
    if plan then
        for _, id in pairs(plan.ByOwner) do proposed[id] = true end
        for _, rows in pairs(plan.ByHelper) do
            for _, id in ipairs(rows) do proposed[id] = true end
        end
    end
    for key, group in pairs(groups) do
        if not records[key] then
            result.Complete = false
            records[key] = {}
        end
        if group.Hold then result.Held = result.Held + 1
        elseif group.Mode == "slice" then result.Split = result.Split + 1
        elseif group.Mode == "atomic" or group.Mode == "serial" then result.Exceptions = result.Exceptions + 1 end
        local offered = false
        for _, id in ipairs(group.Rows) do
            if proposed[id] then
                result.ProposedRows = result.ProposedRows + 1
                offered = true
            end
        end
        if offered then result.Proposed = result.Proposed + 1 end
    end

    -- Include inventory-only originals even when no row is ready for matching.
    for key, row in pairs(records) do
        result.Total = result.Total + 1
        if not groups[key] then result.Unassessed = result.Unassessed + 1 end
        local current = current_evidence(api, review.BatchId, row, groups[key])
        if not current and (row.ScheduledPin ~= nil or row.PickupPin ~= nil) then
            result.Stale = result.Stale + 1
        end
        if not current or row.ScheduledPin == nil then result.UnknownScheduled = result.UnknownScheduled + 1
        elseif row.ScheduledPin then result.Scheduled = result.Scheduled + 1 end
        if not current or row.PickupPin == nil then result.UnknownPickup = result.UnknownPickup + 1
        elseif row.PickupPin then result.PickedUp = result.PickedUp + 1 end
    end
    if result.Complete and result.Total > 0 and result.UnknownScheduled == 0 then
        result.Percent = 100 * result.Scheduled / result.Total
        result.Met = result.Scheduled * 10000 >= result.Total * result.TargetBasisPoints
    end
    return result
end
