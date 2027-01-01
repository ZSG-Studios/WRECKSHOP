-- DB87 selected-source envelope. Length includes the original LF.
function valid_length(length)
    return type(length) == "number" and length >= 1 and length <= 8192 and length % 1 == 0
end

function read(raw, offset, length)
    if type(raw) ~= "string" or not valid_length(length) or type(offset) ~= "number"
        or offset < 1 or offset > #raw - length or offset % 1 ~= 0
        or raw:byte(offset) ~= 10 or raw:find("\n", offset + 1, true) ~= offset + length then
        return nil
    end
    return raw:sub(offset + 1, offset + length)
end
