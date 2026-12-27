local function onTick(movement: number, positionMm: number, contact: number, steps: number, hits: number)
    local nextSteps = steps + 1
    local nextHits = hits + contact
    return movement, positionMm, nextSteps, nextHits, contact
end

-- Validate ABI v2 before calling the movement rule.
local readu32 = buffer.readu32
local readi32 = buffer.readi32
local writeu32 = buffer.writeu32
local writei32 = buffer.writei32
local length = buffer.len

return function(data)
    if type(data) ~= "buffer" or length(data) ~= 48 then
        return nil
    end
    if readu32(data, 0) ~= 48 or readu32(data, 4) ~= 2
        or readu32(data, 8) == 0 or readu32(data, 12) == 0
        or readu32(data, 16) == 0 or readu32(data, 44) ~= 0 then
        return nil
    end

    local caps = readu32(data, 20)
    local positionMm = readi32(data, 24)
    local movement = readi32(data, 28)
    local contact = readu32(data, 32)
    local steps = readu32(data, 36)
    local hits = readu32(data, 40)
    if caps > 7 or positionMm < -9000 or positionMm > 9000 or movement < -1 or movement > 1
        or contact > 1 or hits > steps or steps == 4294967295 then
        return nil
    end
    if (caps % 2 == 0 and movement ~= 0) or (caps % 4 < 2 and positionMm ~= 0)
        or (caps < 4 and contact ~= 0) then
        return nil
    end

    local dx, observedPositionMm, nextSteps, nextHits, contactAck = onTick(movement, positionMm, contact, steps, hits)
    -- The first six words and reserved word already match the reply.
    writei32(data, 24, dx)
    writei32(data, 28, observedPositionMm)
    writeu32(data, 32, nextSteps)
    writeu32(data, 36, nextHits)
    writeu32(data, 40, contactAck)
    return data
end
