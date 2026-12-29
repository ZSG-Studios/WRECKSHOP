-- Independent logical-tick model. A lost event consumes the same four draws as any other.
local limits = {
    latencyTicks = 1000000, jitterTicks = 1000000, reorderDelayTicks = 1000000,
    lossPer10000 = 10000, duplicatePer10000 = 10000, reorderPer10000 = 10000
}

function schedule(events, policy, data, common)
    assert(data.is_array(events) and data.is_object(policy), "expected events and a policy")
    local config = {seed = policy.seed}
    if not common.integer(config.seed, 1, 2147483646) then return nil, "invalid seed" end
    for name, value in pairs(policy) do
        if name ~= "seed" then
            if not limits[name] or not common.integer(value, 0, limits[name]) then return nil, "invalid " .. name end
            config[name] = value
        end
    end
    for name in pairs(limits) do config[name] = config[name] or 0 end
    local unique = {}
    for _, id in ipairs(events) do
        if not common.opaque(id) or unique[id] then return nil, "Event IDs must be unique opaque synthetic IDs" end
        unique[id] = true
    end

    local state = config.seed
    local function draw(limit)
        state = state * 48271 % 2147483647
        return state % limit
    end
    local deliveries, decisions = data.array(), data.array()
    local counts = {inputs = #events, dropped = 0, duplicates = 0, reorderDelays = 0, outOfOrderOriginals = 0}
    for i, id in ipairs(events) do
        local tick = i - 1
        local lost = draw(10000) < config.lossPer10000
        local jitter = draw(config.jitterTicks + 1)
        local duplicate = draw(10000) < config.duplicatePer10000
        local reorder = draw(10000) < config.reorderPer10000
        local extra = reorder and config.reorderDelayTicks or 0
        local due = tick + config.latencyTicks + jitter + extra
        decisions[i] = {eventId = id, sourceTick = tick, dropped = lost, jitterTicks = jitter,
                        duplicateSelected = duplicate, reorderSelected = reorder, reorderDelayTicks = extra}
        if lost then
            counts.dropped = counts.dropped + 1
        else
            decisions[i].deliveryTick = due
            if extra > 0 then counts.reorderDelays = counts.reorderDelays + 1 end
            if duplicate then counts.duplicates = counts.duplicates + 1 end
            for copy = 0, (duplicate and 1 or 0) do
                table.insert(deliveries, {eventId = id, sourceTick = tick, deliveryTick = due + copy, copy = copy})
            end
        end
    end
    table.sort(deliveries, function(a, b)
        if a.deliveryTick ~= b.deliveryTick then return a.deliveryTick < b.deliveryTick end
        if a.sourceTick ~= b.sourceTick then return a.sourceTick < b.sourceTick end
        return a.copy < b.copy
    end)
    local high = -1
    for _, item in ipairs(deliveries) do
        if item.copy == 0 then
            if item.sourceTick < high then counts.outOfOrderOriginals = counts.outOfOrderOriginals + 1
            else high = item.sourceTick end
        end
    end
    counts.deliveries = #deliveries
    return {schemaVersion = 1, policy = config, inputIds = events, decisions = decisions,
            deliveries = deliveries, counts = counts}
end

local function label(row, tick)
    return string.format("%s@%d/%d", row.eventId, tick, row.copy)
end

function exercise(ctx, spec, work, data, common)
    local result, reason = schedule(spec.events, spec.policy, data, common)
    if spec.operation == "refuse" then
        assert(not result and reason and reason == spec.refusal, "unexpected impairment refusal " .. tostring(reason))
        return {refusal = reason}
    end
    assert(result and not reason and spec.expected, "unexpected impairment refusal " .. tostring(reason))
    local seen, order = {}, data.array()
    if spec.operation == "schedule" then
        for i, row in ipairs(result.decisions) do
            assert(row.eventId == spec.events[i] and row.sourceTick == i - 1, "decision binding differs")
        end
        assert(#result.decisions == #spec.events, "missing decisions")
        for _, row in ipairs(result.deliveries) do table.insert(order, label(row, row.deliveryTick)) end
        common.compare(data, {order = order, counts = result.counts}, spec.expected, "schedule")
    elseif spec.operation == "repeat" then
        common.compare(data, schedule(spec.events, spec.policy, data, common), result, "seed replay")
        local dropped = data.array()
        for _, row in ipairs(result.decisions) do
            if row.dropped then
                assert(row.deliveryTick == nil and not spec.expected.delivered and
                       row.duplicateSelected == spec.expected.duplicateSelected, "loss ledger differs")
                seen[row.eventId] = true
                table.insert(dropped, row.eventId)
            end
        end
        for _, delivery in ipairs(result.deliveries) do
            assert(not seen[delivery.eventId], "a dropped event was delivered")
        end
        common.compare(data, dropped, spec.expected.dropped, "loss identity")
    elseif spec.operation == "consume" then
        local cursor, effects = 1, data.array()
        for tick = 0, spec.lastTick do
            while result.deliveries[cursor] and result.deliveries[cursor].deliveryTick == tick do
                local item = result.deliveries[cursor]
                table.insert(order, label(item, tick))
                if not seen[item.eventId] then
                    seen[item.eventId] = true
                    table.insert(effects, item.eventId)
                end
                cursor = cursor + 1
            end
        end
        assert(cursor == #result.deliveries + 1 and not seen[spec.expected.absent], "pending or lost event delivered")
        common.compare(data, order, spec.expected.order, "consumer delivery")
        common.compare(data, effects, spec.expected.effects, "consumer effects")
        result.effects = effects
    else
        raise("unknown impairment operation")
    end
    return result
end
