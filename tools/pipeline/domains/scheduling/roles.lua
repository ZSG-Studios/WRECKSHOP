-- Resolve the permanent queue keys from the project directory and the
-- reviewed Codex roster. A title identifies a candidate, never availability.
local function titles(directory)
    local active, names = false, {}
    for line in directory:gmatch("[^\r\n]+") do
        if line:match("^## ") then
            active = line == "## Role directory"
        elseif active then
            local team, key = line:match("^| ([^|]+) | ([^|]+) | ")
            if team and team ~= "Team" and team ~= "---" and key ~= "Voice" then
                local title = team .. " · " .. key
                if team == "Control" then
                    title = key == "Daybreak" and "Daybreak · Lead" or key
                elseif team == "Foundry" and key == "Foundry Validation" then
                    title = "Foundry · Validation"
                end
                names["WRECKSHOP · " .. title] = {key = key, workflow = team == "Workflow"}
            end
        end
    end
    return names
end

function resolve(directory, roster)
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
