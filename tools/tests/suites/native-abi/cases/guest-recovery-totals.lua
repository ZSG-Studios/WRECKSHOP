-- Each refused request must have a successful recovery.
function check(lines)
    local total = 0
    for _, line in ipairs(lines) do
        if line:match("^%d+ accepted,") then
            total = total + 1
            assert(line == "16 accepted, 35 refused, 35 recovered", "ABI guest recovery differs: " .. line)
        end
    end
    assert(total == 1, "ABI guest needs exactly one recovery summary")
    return true
end
