-- Sandbox pairs wraps nil as an empty table and treats a "pairs" field as a method.
function empty(values)
    assert(type(values) == "table", "Expected a launch table")
    if values.pairs ~= nil then return false end
    for _ in pairs(values) do return false end
    return true
end
