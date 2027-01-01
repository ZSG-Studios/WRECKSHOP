-- Discovery entry points are also usable on an unmodified checkout.
-- The addon and experience formats intentionally allow only strings and arrays of strings.
local function issue(list, text)
    table.insert(list, "inventory: " .. text)
end

local function array(text)
    if text:sub(1, 1) ~= "[" or text:sub(-1) ~= "]" then return nil end
    local tail = text:sub(2, -2):match("^%s*(.-)%s*$")
    local values = {}
    while tail ~= "" do
        local value, remaining = tail:match('^"([^"\\]*)"%s*(.*)$')
        if not value then return nil end
        table.insert(values, value)
        if remaining == "" then break end
        tail = remaining:match("^,%s*(.*)$")
        if not tail then return nil end
    end
    return values
end

local function manifest(root, name, errors)
    local file = path.join(root, name)
    if not os.isfile(file) then issue(errors, "missing input " .. name); return nil end
    local fields = {}
    for line in (io.readfile(file) .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        if not line:match("^%s*$") and not line:match("^%s*#") then
            local key, raw = line:match("^([a-z_]+) = (.-)%s*$")
            local value = raw and (raw:match('^"([^"\\]*)"$') or array(raw))
            if not value then issue(errors, "unreadable line in " .. name .. ": " .. line); return nil end
            if fields[key] then issue(errors, "duplicate key " .. key .. " in " .. name); return nil end
            fields[key] = value
        end
    end
    return fields
end

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    if #a ~= #b then return false end
    for i, value in ipairs(a) do if value ~= b[i] then return false end end
    return true
end

local function compare_manifest(root, name, want, errors, fields)
    -- False records a failed read. Only an unchecked file needs parsing here.
    if fields == nil then fields = manifest(root, name, errors) end
    if not fields then return end
    local keys = {}
    for key in pairs(want) do keys[key] = true end
    for key in pairs(fields) do keys[key] = true end
    for key in pairs(keys) do
        if not same(fields[key], want[key]) then issue(errors, "mismatch " .. name .. ": " .. key) end
    end
end

local function allowed(root, name, declared, extra_tests, errors)
    local folder = path.join(root, name)
    for _, file in ipairs(os.files(path.join(folder, "**"), {hidden = true})) do
        local rel = path.relative(file, folder):gsub("\\", "/")
        if not declared[rel] and not (extra_tests and rel:match("^tests/[^/]+/")) then
            issue(errors, "unexpected file " .. name .. "/" .. rel)
        end
    end
end

local function package_files(root, item, suites, errors, fields)
    local dir = item.Path .. "/"
    compare_manifest(root, dir .. "addon.toml", {
        id = item.Id, version = item.Version, language = item.Language, shared = item.Shared,
        client = "client/profile.toml", server = "server/profile.toml"
    }, errors, fields)
    local declared = {["addon.toml"] = true, ["tests/validation.toml"] = true}
    for _, realm in ipairs({"client", "server"}) do
        local profile = {realm = realm, module = item.Shared}
        local file = realm .. "/profile.toml"
        declared[file] = true
        if realm == "server" then profile.requests = item.ServerRequests end
        compare_manifest(root, dir .. file, profile, errors)
    end
    local name = dir .. "tests/validation.toml"
    local validation = manifest(root, name, errors)
    if validation then
        if not suites[validation.suite] then
            issue(errors, "unknown suite " .. tostring(validation.suite) .. " in " .. name)
        else
            compare_manifest(root, name, {suite = item.Suite}, errors, validation)
        end
    end
    for _, source in ipairs(item.Sources) do
        local rel = item.Shared .. "/" .. source
        local file = path.join(root, dir, rel)
        declared[rel] = true
        if not os.isfile(file) then issue(errors, "missing input " .. dir .. rel)
        elseif os.filesize(file) == 0 then issue(errors, "empty input " .. dir .. rel) end
    end
    allowed(root, item.Path, declared, false, errors)
end

local function experience_files(root, item, errors, fields)
    local dir = item.Path .. "/"
    local files = {
        ["experience.toml"] = {id = item.Id, version = item.Version, game_mode = item.GameMode, addons = item.Addons},
        ["shared/profile.toml"] = {game_mode = item.GameMode},
        ["client/profile.toml"] = {realm = "client", addons = item.Client},
        ["server/profile.toml"] = {realm = "server", addons = item.Server}
    }
    if item.Suite then files["tests/validation.toml"] = {suite = item.Suite} end
    for file, values in pairs(files) do
        local parsed
        if file == "experience.toml" then parsed = fields end
        compare_manifest(root, dir .. file, values, errors, parsed)
    end
    if item.Documentation then
        if item.Documentation ~= "README.md" then issue(errors, "Documentation must be README.md for " .. item.Path)
        elseif not os.isfile(path.join(root, dir, "README.md")) then issue(errors, "missing input " .. dir .. "README.md") end
        files["README.md"] = true
    end
    allowed(root, item.Path, files, item.Suite, errors)
end

local function compare_set(root, kind, folders, file, records, suites, errors)
    local current, found, seen = {}, {}, {}
    for _, item in ipairs(records) do
        if item.State == "current" then current[item.Path] = item end
    end
    for _, folder in ipairs(os.dirs(path.join(root, folders), {hidden = true})) do
        local rel = path.relative(folder, root):gsub("\\", "/")
        local item = manifest(root, rel .. "/" .. file, errors)
        found[rel] = item or false
        if item then
            if not current[rel] or current[rel].Id ~= item.id then
                issue(errors, "unexpected " .. kind .. " " .. tostring(item.id) .. " at " .. rel)
            end
            if item.id then
                seen[item.id] = (seen[item.id] or 0) + 1
                if seen[item.id] == 2 then issue(errors, "duplicate " .. kind .. " " .. item.id) end
            end
        end
    end
    for rel, item in pairs(current) do
        local fields = found[rel]
        if (fields and fields.id) ~= item.Id then issue(errors, "missing " .. kind .. " " .. item.Id .. " at " .. rel) end
        if kind == "experience" and ((not item.Suite) == (not item.SuitePending)) then
            issue(errors, "experience " .. item.Id .. " needs exactly one of Suite or SuitePending")
        end
        if fields ~= nil then
            if kind == "package" then package_files(root, item, suites, errors, fields)
            else experience_files(root, item, errors, fields) end
        end
    end
end

local function unique(items, key, kind, errors)
    local seen = {}
    for _, item in ipairs(items) do
        local value = key and item[key] or item
        if seen[value] == 1 then issue(errors, "duplicate record " .. kind .. " " .. value) end
        seen[value] = (seen[value] or 0) + 1
    end
    return seen
end

function packages(root, inventory)
    local errors = {}
    unique(inventory.Members, "Path", "member", errors)
    unique(inventory.Packages, "Id", "package ID", errors)
    unique(inventory.Packages, "Path", "package path", errors)
    unique(inventory.Experiences, "Id", "experience", errors)
    unique(inventory.Experiences, "Path", "experience path", errors)
    unique(inventory.Subjects, "Id", "subject", errors)
    unique(inventory.Suites, "Id", "suite", errors)
    unique(inventory.Checks, "Id", "check", errors)
    unique(inventory.Files, nil, "file", errors)
    unique(inventory.Commands.Xmake, nil, "xmake command", errors)
    unique(inventory.Commands.Launcher, nil, "launcher command", errors)
    local languages = unique(inventory.Languages, nil, "language", errors)
    for _, item in ipairs(inventory.Packages) do
        if item.State == "current" and not languages[item.Language] then
            issue(errors, "unknown language " .. item.Language .. " for package " .. item.Id)
        end
    end
    local suites = {}
    for _, suite in ipairs(inventory.Suites) do
        if suite.State == "current" then suites[suite.Id] = true end
        local seen = {}
        for _, key in ipairs({"Cases", "Pass", "Refused", "Control"}) do
            for _, id in ipairs(suite[key] or {}) do
                if seen[id] == 1 then issue(errors, "duplicate case " .. suite.Id .. "/" .. id) end
                seen[id] = (seen[id] or 0) + 1
            end
        end
    end
    compare_set(root, "package", "addons/*/*", "addon.toml", inventory.Packages, suites, errors)
    compare_set(root, "experience", "experiences/*", "experience.toml", inventory.Experiences, suites, errors)
    return errors
end

function movement(packages, languages)
    local supported = {"rust", "c", "cpp", "zig", "odin", "c3", "assemblyscript", "csharp", "luau"}
    local errors = {}
    for _, language in ipairs(#languages > 0 and languages or supported) do
        local count = 0
        for _, item in ipairs(packages) do
            if item.State == "current" and item.Language == language and item.Id == "movement-" .. language
                    and item.Suite == "movement-abi-v2" then count = count + 1 end
        end
        if count ~= 1 then issue(errors, "expected one current movement package for " .. language) end
    end
    return errors
end

function worker_suite(item)
    return item.Id == "movement-abi-v2" and item.State == "current" and item.Runner == "worker"
        and item.Abi == 2 and same(item.Cases, {"shared-worker-fixture"})
end

function qualification(root, inventory)
    local text = io.readfile(path.join(root, "markdowns/plan/delivery.md"))
    local errors, seen, found, listed = {}, {}, {}, {}
    local sections, inside = 0, false
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        if line:match("^## ") then
            inside = line:match("^## Qualification order%s*$") ~= nil
            if inside then sections = sections + 1 end
        elseif inside and line:match("^%s*|%s*%[") then
            local id, lead, stage = line:match("^| %[(.-)%]%([^)]*%) |[^|]*| ([^|]-) | (%d+) |")
            if not id then issue(errors, "malformed qualification row")
            else
                if seen[id] then issue(errors, "duplicate qualification row " .. id) end
                seen[id] = true
                found[id .. "|" .. lead .. "|" .. stage] = true
            end
        end
    end
    if sections ~= 1 then return {"inventory: expected one qualification section"} end
    for _, check in ipairs(inventory.Checks) do listed[check.Id .. "|" .. check.Lead .. "|" .. check.Stage] = true end
    for key in pairs(found) do if not listed[key] then issue(errors, "missing check " .. key) end end
    for key in pairs(listed) do if not found[key] then issue(errors, "unexpected check " .. key) end end
    return errors
end
