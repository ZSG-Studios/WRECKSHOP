-- Compare against values retained before reading the Host result.
local empty_status = string.rep("\0", 8)
local bound_status = string.char(1) .. string.rep("\0", 7)
local reserved = string.rep("\0", 64)

function require_original_row(span, offset, observed)
    assert(type(observed) == "string" and span and offset > 0 and span == observed .. "\n",
        "selected retained anchor byte locator differs")
end

function require_bound(selection, actual, pending)
    assert(type(selection) == "string" and #selection == 512 and selection:sub(1, 8) == "WSGTSEL1"
        and selection:sub(441, 448) == empty_status and selection:sub(449) == reserved,
        "missing frozen original selected source")
    assert(pending == false and type(actual) == "string" and #actual == 512
        and actual:sub(1, 8) == "WSGTRES1" and actual:sub(9, 440) == selection:sub(9, 440)
        and actual:sub(449) == reserved, "actual native selected result differs from original source")
    assert(actual:sub(441, 448) == bound_status, "actual original Host refused selected gameplay startup")
end
