function digest(file)
    assert(os.isfile(file) and not os.islink(file), "expected regular input " .. file)
    return hash.sha256(file):upper()
end

function integer(value, minimum, maximum)
    return type(value) == "number" and value % 1 == 0 and value >= minimum and
           (not maximum or value <= maximum)
end

function opaque(id)
    return type(id) == "string" and #id <= 128 and id:match("^[a-zA-Z0-9][a-zA-Z0-9._%-]*$") ~= nil
end

-- Match every field in both directions. Distinguish JSON null, a missing member and an empty container.
function compare(data, actual, expected, where)
    if actual == expected then return end
    if type(actual) ~= "table" or type(expected) ~= "table" or
       data.is_array(actual) ~= data.is_array(expected) or data.is_object(actual) ~= data.is_object(expected) then
        raise("%s expected %s, observed %s", where, tostring(expected), tostring(actual))
    end
    for key, value in pairs(expected) do
        compare(data, actual[key], value, where .. "." .. tostring(key))
    end
    for key in pairs(actual) do
        assert(expected[key] ~= nil, where .. " unexpected field " .. tostring(key))
    end
end
