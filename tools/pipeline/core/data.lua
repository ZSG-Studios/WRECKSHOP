-- JSON files are data only. The decoder must not collapse repeated keys or
-- reinterpret an empty array as an object when checking selections.
local json = import("core.base.json", {anonymous = true})

function is_array(value)
    if type(value) ~= "table" or value == json.purenull then return false end
    local n = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
        n = n + 1
    end
    return n == #value and (n > 0 or json.is_marked_as_array(value) == true)
end

function is_object(value)
    if type(value) ~= "table" or value == json.purenull or json.is_marked_as_array(value) then return false end
    for key in pairs(value) do
        if type(key) ~= "string" then return false end
    end
    return true
end

function array(values)
    return json.mark_as_array(values or {})
end

function decode(text, label)
    local pos = 1
    local function invalid(reason)
        raise("%s: %s at byte %d", label or "JSON", reason, pos)
    end
    local function peek()
        pos = text:find("[^ \r\n\t]", pos) or (#text + 1)
        return text:sub(pos, pos)
    end
    local function quoted()
        if text:sub(pos, pos) ~= '"' then invalid("expected a string") end
        local start = pos
        pos = pos + 1
        local escaped = false
        while pos <= #text do
            pos = text:find('[%z\1-\31\\"]', pos) or (#text + 1)
            local token = text:sub(pos, pos)
            if token == '"' then
                pos = pos + 1
                if escaped then return json.decode("[" .. text:sub(start, pos - 1) .. "]")[1] end
                return text:sub(start + 1, pos - 2)
            end
            if token ~= "\\" then invalid("invalid string") end
            escaped = true
            local escape = text:sub(pos + 1, pos + 1)
            if escape == "u" and text:sub(pos + 2, pos + 5):match("^%x%x%x%x$") then
                pos = pos + 6
            elseif escape:match('^["\\/bfnrt]$') then
                pos = pos + 2
            else
                invalid("invalid escape")
            end
        end
        invalid("unterminated string")
    end
    local function parse(depth)
        if depth > 128 then invalid("excessive nesting") end
        local token = peek()
        if token == '"' then return quoted() end
        if token == "{" or token == "[" then
            local object = token == "{"
            local terminal = object and "}" or "]"
            local value = object and {} or array()
            pos = pos + 1
            if peek() == terminal then pos = pos + 1; return value end
            while true do
                local key = #value + 1
                if object then
                    peek()
                    key = quoted()
                    if value[key] ~= nil then invalid("duplicate object key") end
                    if peek() ~= ":" then invalid("missing key delimiter") end
                    pos = pos + 1
                end
                value[key] = parse(depth + 1)
                local delimiter = peek()
                pos = pos + 1
                if delimiter == terminal then return value end
                if delimiter ~= "," then invalid("missing element delimiter") end
            end
        end
        local start = pos
        pos = text:find("[ \r\n\t,}%]]", pos) or (#text + 1)
        local raw = text:sub(start, pos - 1)
        if raw == "true" then return true end
        if raw == "false" then return false end
        if raw == "null" then return json.purenull end
        local mantissa = raw:gsub("[eE][%+%-]?%d+$", "")
        if mantissa:match("^%-?0%d") or
           not (mantissa:match("^%-?%d+$") or mantissa:match("^%-?%d+%.%d+$")) then invalid("invalid value") end
        local number = tonumber(raw)
        if not number or number - number ~= 0 then invalid("invalid number") end
        return number
    end
    local result = parse(0)
    if peek() ~= "" then invalid("trailing data") end
    return result
end

function read(file)
    if not os.isfile(file) or os.islink(file) then raise("Expected ordinary JSON file %s", file) end
    return decode(io.readfile(file, {encoding = "binary"}), file)
end

function write(file, value)
    if os.exists(file) or os.islink(file) then raise("Preserving existing record %s", file) end
    io.writefile(file, json.encode(value, {pure = true}) .. "\n", {encoding = "binary"})
end
