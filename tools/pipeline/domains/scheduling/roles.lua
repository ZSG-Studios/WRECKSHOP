-- Titles identify candidates. The live review still owns availability.
local base_roles = {
    "MAIN", "Voice", "Warden", "Watchdog", "Daybreak Lead", "Daybreak Startup",
    "Daybreak Recovery", "Daybreak Evidence", "Engine", "Gameplay", "Client & Studio",
    "Creator SDK", "Build & Tooling", "QA Infrastructure", "QA Evidence", "QA Release"
}
local prefix = "WRECKSHOP · "
local specialist_states = {reserved=true, starting=true, active=true, paused=true, retiring=true}
local specialist_limit = 16

local function increment(counts, key)
    counts[key] = (counts[key] or 0) + 1
end

local function modern_roles(directory)
    local allowed, found = {}, {}
    for _, role in ipairs(base_roles) do allowed[role] = true end
    local in_directory, count, valid = false, 0, true
    for line in directory:gmatch("[^\r\n]+") do
        if line:match("^## ") then
            in_directory = line == "## Role directory"
        elseif in_directory and line:match("^|%s*Base%s*|") then
            count = count + 1
            local role = line:match("^| Base | ([^|]+) | [^|]+ |$")
            if not role or not allowed[role] or found[role] then valid = false
            else found[role] = true end
        end
    end
    if count == 0 then return nil, false end
    return valid and count == #base_roles and found or nil, true
end

local function row_cells(line)
    if not line:match("^|.*|$") then return end
    local cells = {}
    for value in line:sub(2):gmatch("([^|]*)|") do
        cells[#cells + 1] = (value:gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return cells
end

local function heading(cells, temporary)
    if not cells or #cells ~= 4 then return false end
    if cells[1]:match("^:?-+:?$") then
        for i = 2, 4 do
            if not cells[i]:match("^:?-+:?$") then return false end
        end
        return true
    end
    return (cells[1] == "Title" or cells[1] == "Chat" or cells[1] == "Thread"
        or cells[1] == "Chat title" or cells[1] == "Name")
        and (cells[2] == "Thread" or cells[2] == "Thread ID")
        and (not temporary or (cells[3] == "State" and cells[4] == "Owner"))
end

local function dispatchable(key)
    local folded = key:lower()
    return folded ~= "voice" and folded ~= "watchdog"
end

local function modern_resolve(names, roster)
    local keys, threads, base_keys, candidates, specialists = {}, {}, {}, {}, {}
    for key in pairs(names) do base_keys[key:lower()] = true end
    local section
    local occupied, sections, valid = 0, 0, true
    for line in roster:gmatch("[^\r\n]+") do
        if line:match("^## ") then
            section = line
            if section == "## Temporary specialists" then sections = sections + 1 end
        elseif (section == "## Codex threads" or section == "## Temporary specialists")
            and line:match("^%s*|") then
            local cells = row_cells(line)
            if not heading(cells, section == "## Temporary specialists") then
                local key = cells and cells[1]:match("^" .. prefix .. "(.+)$")
                local thread = cells and cells[2] and cells[2]:match("^`([^%s`|]+)`$")
                local id = thread and thread ~= "-" and thread:lower() or nil
                if key then increment(keys, key:lower()) end
                if id then increment(threads, id) end
                if section == "## Codex threads" then
                    if key and names[key] and id and #cells == 4 and dispatchable(key) then
                        candidates[#candidates + 1] = {key=key, id=id, base=true}
                    end
                else
                    occupied = occupied + 1
                    local state, owner = cells and cells[3], cells and cells[4]
                    local separator = key and key:find(" · ", 1, true)
                    local assignment = separator and key:sub(1, separator - 1)
                    local complete = assignment and assignment:match("^%S") and assignment:match("%S$")
                        and key:sub(separator + #" · "):match("^%S")
                        and not key:find("%c") and not base_keys[key:lower()]
                    if not cells or #cells ~= 4 or not complete or not names[owner]
                        or not specialist_states[state]
                        or (not id and not (thread == "-" and (state == "reserved" or state == "starting"))) then
                        valid = false
                    else
                        specialists[#specialists + 1] = {key=key, id=id}
                        if state == "active" then
                            candidates[#candidates + 1] = {key=key, id=id}
                        end
                    end
                end
            end
        end
    end
    for _, specialist in ipairs(specialists) do
        if keys[specialist.key:lower()] ~= 1 or (specialist.id and threads[specialist.id] ~= 1) then
            valid = false
        end
    end
    local pool = valid and sections == 1 and occupied <= specialist_limit
    local resolved = {}
    for _, candidate in ipairs(candidates) do
        local key, id = candidate.key, candidate.id
        if (candidate.base or pool) and keys[key:lower()] == 1 and threads[id] == 1 then
            resolved[key] = id
        end
    end
    return resolved, {occupied=occupied, limit=specialist_limit,
        available=pool and specialist_limit - occupied or 0, valid=pool}
end

local function titles(directory)
    local active, names = false, {}
    local role_counts, title_counts = {}, {}
    for line in directory:gmatch("[^\r\n]+") do
        if line:match("^## ") then
            active = line == "## Role directory"
        elseif active then
            local team, key = line:match("^| ([^|]+) | ([^|]+) | ")
            if team and team ~= "Team" and team ~= "---" then
                local title = team .. " · " .. key
                if team == "Control" then
                    title = key == "Daybreak" and "Daybreak · Lead" or key
                elseif team == "Foundry" and key == "Foundry Validation" then
                    title = "Foundry · Validation"
                end
                local roster_title = "WRECKSHOP · " .. title
                local role_key, title_key = key:lower(), roster_title:lower()
                role_counts[role_key] = (role_counts[role_key] or 0) + 1
                title_counts[title_key] = (title_counts[title_key] or 0) + 1
                names[roster_title] = {key = key, workflow = team == "Workflow"}
            end
        end
    end
    -- A matching roster row cannot disambiguate conflicting directory rows.
    local unique = {}
    for title, role in pairs(names) do
        local key = role.key:lower()
        if key ~= "voice" and role_counts[key] == 1 and title_counts[title:lower()] == 1 then
            unique[title] = role
        end
    end
    return unique
end

local function legacy_resolve(directory, roster)
    local names, section = titles(directory), nil
    local candidates, threads, keys = {}, {}, {}
    for line in roster:gmatch("[^\r\n]+") do
        if line:match("^## ") then
            section = line
        elseif section == "## Codex threads" or section == "## Warden workflow support" then
            local title, thread = line:match("^| (WRECKSHOP · [^|]+) | `([^%s`|]+)` | ")
            if title then
                local id = thread:lower()
                threads[id] = (threads[id] or 0) + 1
                local role = names[title]
                if role and role.workflow == (section == "## Warden workflow support") then
                    local key = role.key:lower()
                    keys[key] = (keys[key] or 0) + 1
                    candidates[role.key] = id
                end
            end
        end
    end
    local roles = {}
    for key, id in pairs(candidates) do
        if keys[key:lower()] == 1 and threads[id] == 1 then roles[key] = id end
    end
    return roles
end

function resolve(directory, roster)
    local names, modern = modern_roles(directory)
    if modern then
        if not names then return {}, {limit=specialist_limit, available=0, valid=false} end
        return modern_resolve(names, roster)
    end
    -- Keep the original grammar for historical rosters and fixtures. A
    -- specialist section requires the modern directory, so it cannot fall back.
    for line in roster:gmatch("[^\r\n]+") do
        if line == "## Temporary specialists" then return {} end
    end
    return legacy_resolve(directory, roster)
end
