function ids()
    local expected = {}
    for i = 1, 16 do table.insert(expected, "V" .. i) end
    for i = 1, 35 do table.insert(expected, "R" .. i) end
    return expected
end

function check(lines)
    local expected = ids()
    local rows = {}
    for _, line in ipairs(lines) do
        if line:match("^CASES ") then table.insert(rows, line) end
    end
    if #rows == 1 and rows[1] == "CASES " .. table.concat(expected, " ") then return true end

    local positions, seen, details = {}, {}, {}
    for index, id in ipairs(expected) do positions[id] = index end
    for _, row in ipairs(rows) do
        local at = 0
        for id in row:sub(7):gmatch("%S+") do
            at = at + 1
            if seen[id] then table.insert(details, "repeated " .. id) end
            seen[id] = true
            if not positions[id] then
                table.insert(details, "extra " .. id)
            elseif positions[id] ~= at then
                table.insert(details, "out-of-order " .. id .. " at " .. at .. " expected " .. positions[id])
            end
        end
    end
    for _, id in ipairs(expected) do
        if not seen[id] then table.insert(details, "missing " .. id) end
    end
    if #details == 0 then table.insert(details, "noncanonical case list spacing") end
    local reason = #rows == 1 and "ABI guest case names or order differ" or
                   ("ABI guest printed " .. #rows .. " case lists")
    raise("%s: %s", reason, table.concat(details, ", "))
end
