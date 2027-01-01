local pcall = import("lib.lua.pcall", {anonymous = true})
local bytes = import("core.base.bytes", {anonymous = true})

function check(ctx, row, spec)
    assert(row.id == "selected-original-acceptance" and spec.id == row.id, "Wrong acceptance fixture")
    local acceptance = import("tools.pipeline.domains.launch.trial_acceptance",
        {rootdir = ctx.root, anonymous = true})
    local startup = io.readfile(path.join(ctx.root, "tools/pipeline/domains/daybreak/trial_startup.lua"))
    assert(startup:find('import("trial_acceptance"', 1, true), "Production launcher must import the comparator")
    local source_check = assert(startup:find("trial_acceptance.require_original_row(span,offset,commit.originalRaw)", 1, true))
    local freeze = assert(startup:find("selection=raw", source_check, true))
    local result_check = assert(startup:find("trial_acceptance.require_bound(selection,actual,", freeze, true))
    assert(startup:find('accepted={status="host-bound"', result_check, true),
        "Production launcher must check the frozen selection before returning Bound")

    local function refused(message, action, ...)
        local ok, failure = pcall(action, ...)
        assert(not ok and tostring(failure):find(message, 1, true), message)
    end
    local function replace(raw, offset, replacement)
        return raw:sub(1, offset - 1) .. replacement .. raw:sub(offset + #replacement)
    end
    local function digest(raw)
        return (hash.sha256(bytes.new(raw)):gsub("%x%x", function(pair)
            return string.char(tonumber(pair, 16))
        end))
    end
    local original = '{"kind":"laneCommit","sequence":76}'
    local changed = '{"kind":"laneCommit","sequence":77}'
    local source_error = "selected retained anchor byte locator differs"
    acceptance.require_original_row(original .. "\n", 64, original)
    refused(source_error, acceptance.require_original_row, changed .. "\n", 64, original)
    refused(source_error, acceptance.require_original_row, original .. "\n", 0, original)

    -- Use the real wire offsets. Other payload fields are opaque to this comparison.
    local zeros = string.rep("\0", 504)
    local selection = replace("WSGTSEL1" .. zeros, 385, string.char(64))
    selection = replace(selection, 393, string.char(#original + 1))
    selection = replace(selection, 401, digest(original .. "\n"))
    local bound = "WSGTRES1" .. selection:sub(9, 440) .. string.char(1) .. string.rep("\0", 71)
    local result_error = "actual native selected result differs from original source"
    acceptance.require_bound(selection, bound, false)
    refused(result_error, acceptance.require_bound, selection,
        replace(bound, 401, digest(changed .. "\n")), false)
    refused(result_error, acceptance.require_bound, selection, replace(bound, 385, string.char(65)), false)
    refused(result_error, acceptance.require_bound, selection, bound, true)
    refused(result_error, acceptance.require_bound, selection, nil, false)
    refused("missing frozen original selected source", acceptance.require_bound, nil, bound, false)
    refused("actual original Host refused selected gameplay startup", acceptance.require_bound,
        selection, replace(bound, 441, string.char(2)), false)
    return {result = "pass", originalBound = true, changedRowRefused = true,
        changedLocatorRefused = true, changedResultRefused = true, unboundRefused = true}
end
