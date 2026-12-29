function ids()
    local result = {}
    for _, group in ipairs({{"N", 8}, {"A", 3}, {"B", 6}, {"C", 6}, {"D", 7}, {"E", 4}, {"K", 1}}) do
        for i = 1, group[2] do table.insert(result, group[1] .. i) end
    end
    return result
end

-- A control, a foreign binary or an unregistered test cannot witness a worker case.
function check(blocks, inventory)
    local required, covered = {}, {}
    for _, id in ipairs(ids()) do required[id] = true end
    for binary, list in pairs(inventory) do
        local registered = {}
        for _, name in ipairs(list) do registered[name] = true end
        for _, name in ipairs(blocks[binary].names) do
            assert(registered[name], "Unexpected ABI test " .. binary .. ": " .. name)
            local leaf = name:match("([^:]+)$")
            local prefix, tail = leaf:match("^([a-z]%d+)_(.+)$")
            if prefix and not tail:match("^control_") then
                local id = prefix:upper()
                assert(required[id], "Unexpected ABI worker case " .. id)
                covered[id] = true
            end
        end
    end
    for id in pairs(required) do
        assert(covered[id], "Missing ABI worker case " .. id)
    end
    return true
end
