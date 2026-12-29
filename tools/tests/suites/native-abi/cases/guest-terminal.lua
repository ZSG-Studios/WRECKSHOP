-- The worker checks managed queries after the exchange totals.
function check(lines)
    local marker = "PASS  ABI v2 movement, permissions, malformed inputs and recovery"
    assert(#lines == 3 and lines[1]:match("^CASES ") and
           lines[2] == "16 accepted, 35 refused, 35 recovered" and lines[3] == marker,
           "ABI guest lacks one terminal worker pass after the case list and totals")
    return true
end
