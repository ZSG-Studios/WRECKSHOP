-- Share the reviewed native selectors with the build adapter. Each selected
-- filter remains exact and a focused receipt never becomes a workspace pass.
local data = import("data", {rootdir=os.scriptdir(), anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})
local order = {"timing", "presentation", "protocol-diagnostics", "control-files", "lifecycle", "restoration-job", "restoration-stop", "restoration-adapter", "adapter-timing", "peer-timing", "native-timing", "applied-input", "deadline-fixtures"}

function inventory(root)
    local dir = path.join(root, "tools", "tests")
    local inventory = data.read(path.join(dir, "expected.json"))
    local source = data.read(path.join(dir, "server-groups.json"))
    assert(source.schema == 1 and data.is_array(source.groups) and #source.groups == #order,
           "Missing registered server groups")
    local groups, seen, total = {}, {}, 0
    for index, group in ipairs(source.groups) do
        assert(group.name == order[index] and data.is_array(group.parts), "Wrong server group identity")
        local cases = {}
        for _, part in ipairs(group.parts) do
            local names = inventory[part.key]
            assert(data.is_array(names) and #names > 0, "Empty server inventory " .. part.key)
            for _, name in ipairs(names) do
                assert(type(name) == "string" and name:sub(1, #part.prefix) == part.prefix and
                       name:match("^[%w_:]+$") and not seen[name], "Duplicate or misplaced selector in " .. part.key)
                seen[name] = true
                table.insert(cases, name)
            end
        end
        assert(#cases == group.count and hash.sha256(bytes(table.concat(cases, "\n"))):upper() == group.sha256,
               "Changed test-server selectors for " .. group.name)
        groups[group.name] = cases
        total = total + #cases
    end
    assert(total == 235, "Incomplete server test inventory")
    return groups, inventory.Subjects
end

local function native_index(root)
    local registry = import("registry", {rootdir=os.scriptdir(), anonymous=true})
    local suite = registry.read(path.join(root, "tools/tests/suites/native-rust-server"))
    local index = {}
    for _, row in ipairs(suite.cases) do
        local entry = data.read(path.join(suite.suite_dir, row.file))
        assert(row.id == entry.id and type(entry.filter) == "string" and entry.filter:match("^[%w_:]+$") and
               not index[entry.filter], "Invalid or repeated native server selector " .. row.id)
        assert(type(entry.source) == "string" and entry.source:match("^game/[%w_/%-]+%.rs$") and
               os.isfile(path.join(root, entry.source)) and not os.islink(path.join(root, entry.source)),
               "Missing native server source for " .. row.id)
        index[entry.filter] = row
    end
    return index
end

function gaps(root)
    local groups = inventory(root)
    local index, missing = native_index(root), {}
    for _, group in ipairs(order) do
        local absent = {}
        for _, filter in ipairs(groups[group]) do
            if not index[filter] then table.insert(absent, filter) end
        end
        if #absent > 0 then table.insert(missing, {name=group, filters=absent}) end
    end
    return missing
end

function select_groups(root, selector)
    local groups, subjects = inventory(root)
    local focused = selector:sub(1,8) == "focused+"
    local names = focused and selector:sub(9) or selector
    assert(focused or not names:find("+",1,true), "Use focused+ for multiple server selectors")
    local seen, filters, selected = {}, {}, {}
    for name in (names .. "+"):gmatch("(.-)%+") do
        assert(groups[name] and not seen[name], "Expected distinct registered server selectors")
        assert(not focused or name ~= "applied-input", "Select applied-input separately")
        seen[name] = true
        selected[name] = groups[name]
        for _, test in ipairs(groups[name]) do table.insert(filters, test) end
    end
    local subject = "workspace/test-server/" .. (focused and "focused" or selector)
    local matches = 0
    for _, item in ipairs(subjects) do
        if item.Id == subject and item.State == "current" then matches = matches + 1 end
    end
    assert(matches == 1 and #filters > 0, "Missing or ambiguous server test subject")
    local index = native_index(root)
    for _, filter in ipairs(filters) do
        assert(index[filter], "Missing exact native-rust-server registration for " .. filter)
    end
    return {subject=subject, filters=filters, selector=selector, focused=focused, groups=selected}
end

function confirm(selection, result)
    local count = #selection.filters
    local digest = hash.sha256(bytes(table.concat(selection.filters, "\n"))):upper()
    assert(data.is_object(result) and result.subject == selection.subject and result.result == "pass" and
           result.exitCode == 0 and data.is_object(result.focused) and result.focused.outputExceeded == false and
           result.focused.selected == count and result.focused.caseSha256 == digest and
           data.is_object(result.counts) and result.counts.selected == count and result.counts.passed == count,
           "The server receipt differs from the selected exact filters for " .. selection.selector)
    for _, key in ipairs({"failed", "ignored", "skipped", "blocked", "cancelled"}) do
        assert(result.counts[key] == nil or result.counts[key] == 0, "Unexpected server count for " .. key)
    end
    local names = result.focused.selectors
    assert(data.is_array(names), "Missing ordered server selectors")
    local index = 0
    for name in selection.selector:gsub("^focused%+", ""):gmatch("[^+]+") do
        index = index + 1
        assert(names[index] == name, "Unexpected server selector at " .. index)
    end
    assert(#names == index, "Unexpected server selector count")
    local groups = result.focused.groups
    assert(data.is_object(groups), "Missing server group receipts")
    for name in pairs(groups) do assert(selection.groups[name], "Unexpected server group " .. name) end
    for name, expected in pairs(selection.groups) do
        local actual = groups[name]
        assert(data.is_array(actual) and #expected == #actual, "Incomplete server group " .. name)
        for index, filter in ipairs(expected) do
            assert(actual[index] == filter, "Server group differs at " .. filter)
        end
    end
end
