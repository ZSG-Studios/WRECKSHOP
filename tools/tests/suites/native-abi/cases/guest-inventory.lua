-- Every movement package must have run on the same worker.
function check(matrix)
    local languages = {"rust", "c", "cpp", "zig", "odin", "c3", "assemblyscript", "csharp", "luau"}
    local profiles = {csharp = "dotnet", luau = "luau"}
    assert(type(matrix.guests) == "table" and #matrix.guests == #languages,
           "ABI needs one guest for each of the nine supported languages")
    for i, lang in ipairs(languages) do
        local guest = matrix.guests[i]
        local id = "movement-" .. lang
        assert(guest.addon == id and guest.language == lang and guest.profile == (profiles[lang] or "direct"),
               "ABI expected " .. id .. " at guest " .. i)
        assert(guest.entered == true and guest.result == "pass" and guest.worker_sha256 == matrix.worker_sha256,
               "ABI worker did not complete " .. id)
    end
    return true
end
