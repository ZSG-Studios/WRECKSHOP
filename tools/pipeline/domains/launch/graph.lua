-- Decode the depth-prefixed Cargo {p}|{f} format. Keep repeated edges for origin evidence.
local function parse_row(line)
    local raw = line:gsub(" %(%*%)$", "")
    local level, name, version, tail, featurelist =
        raw:match("^(%d+)([A-Za-z_][%w_%-]*) v([^%s|]+)([^|]*)|([A-Za-z0-9_.,+/%-]*)$")
    if not level then raise("Unreadable Cargo tree row: %s", line) end
    tail = tail:gsub("^ %(proc%-macro%)", "")
    local origin
    if tail ~= "" then
        origin = tail:match("^ %(([^()|\r\n]+)%)$")
        if not origin or origin == "proc-macro" or origin == "*" then
            raise("Unreadable Cargo tree row: %s", line)
        end
    end
    local features = {}
    for feature in featurelist:gmatch("[^,]+") do table.insert(features, feature) end
    return tonumber(level), {name = name, version = version, path = origin, features = features}
end

function parse(lines)
    local stack, rows = {}, {}
    for _, line in ipairs(lines) do
        local depth, row = parse_row(line)
        if depth > #stack or (depth == 0 and #rows > 0) then
            raise("Unexpected Cargo tree depth: %s", line)
        end
        row.parent = stack[depth]
        while #stack > depth do table.remove(stack) end
        table.insert(stack, row)
        table.insert(rows, row)
    end
    if #rows == 0 then raise("Cargo reported an empty role graph.") end
    return rows
end

local origins = {
    wreckshop = "game", bevy = "engine/bevy",
    bevy_rapier2d = "engine/rapier/bindings/bevy_rapier/bevy_rapier2d",
    bevy_rapier3d = "engine/rapier/bindings/bevy_rapier/bevy_rapier3d",
    lightyear = "engine/lightyear/crates/core/lightyear", bevy_replicon = "engine/bevy_replicon"
}

local function contains(values, value)
    for _, item in ipairs(values) do if item == value then return true end end
    return false
end

local function check_origin(root, row, problems)
    local name, relative = row.name
    if row.path and path.is_absolute(row.path) then
        relative = path.relative(path.normalize(row.path), root):gsub("\\", "/")
    end
    if origins[name] then
        if relative ~= origins[name] then
            table.insert(problems, name .. " must resolve from " .. origins[name] .. ".")
        end
    elseif name:match("^bevy_") and name ~= "bevy_mikktspace" then
        if not relative or not relative:match("^engine/bevy/crates/") then
            table.insert(problems, name .. " must resolve from vendored Bevy.")
        end
    elseif name:match("^lightyear_") then
        if not relative or not relative:match("^engine/lightyear/crates/") then
            table.insert(problems, name .. " must resolve from vendored Lightyear.")
        end
    elseif row.path and (not relative or relative == ".." or relative:match("^%.%./")
            or relative:match("^[a-zA-Z]:") or relative:match("^/")) then
        table.insert(problems, name .. " resolves outside the checkout.")
    end
end

local function check_role(root, role, rows, problems)
    if rows[1].name ~= "wreckshop" then
        table.insert(problems, "Graph must start at wreckshop.")
        return
    end
    local other = role == "server" and "client" or "server"
    local required = {
        wreckshop = {role}, bevy = {"std", "multi_threaded", "bevy_log", "bevy_state"},
        bevy_rapier2d = {"dim2"}, bevy_rapier3d = {"dim3"}, bevy_replicon = {},
        lightyear = {role, "std", "replication", "prediction", "interpolation", "netcode", "udp"}
    }
    local seen = {}
    for _, row in ipairs(rows) do
        local name = row.name
        seen[name] = true
        for _, feature in ipairs(required[name] or {}) do
            if not contains(row.features, feature) then
                table.insert(problems, name .. " lacks required feature " .. feature .. ".")
            end
        end
        if (name == "wreckshop" or name == "lightyear") and contains(row.features, other) then
            table.insert(problems, name .. " enables the opposite role " .. other .. ".")
        end
        check_origin(root, row, problems)
        if role == "server" and (name == "bevy" or name == "bevy_rapier2d" or name == "bevy_rapier3d")
                and contains(row.features, "default") then
            table.insert(problems, name .. " enables default features on server.")
        end
    end
    for _, name in ipairs({"wreckshop", "bevy", "bevy_rapier2d", "bevy_rapier3d", "lightyear", "bevy_replicon"}) do
        if not seen[name] then table.insert(problems, "Missing required package " .. name .. ".") end
    end
end

local forbidden = {bevy_render = true, bevy_winit = true, winit = true, bevy_audio = true,
                   cpal = true, wgpu = true, gpui = true}
local function closure(rows)
    local found, messages = {}, {}
    for _, row in ipairs(rows) do
        local name = row.name
        local family = name:gsub("_", "-")
        if forbidden[name] or family:match("^gpui%-") or family == "wgpu-core" or family == "wgpu-hal"
                or family:match("^wgpu%-core%-") or family:match("^wgpu%-hal%-") then
            found[name] = true
        end
    end
    for name in pairs(found) do table.insert(messages, "Forbidden server package " .. name .. ".") end
    table.sort(messages)
    return messages
end

function analyze(root, server_lines, client_lines)
    local server, client = parse(server_lines), parse(client_lines)
    local problems = {}
    check_role(root, "server", server, problems)
    check_role(root, "client", client, problems)
    for _, problem in ipairs(closure(server)) do table.insert(problems, problem) end
    local control = closure(client)
    if not contains(control, "Forbidden server package bevy_render.") then
        table.insert(problems, "Client negative did not name bevy_render.")
    end
    if #problems > 0 then raise("%s", table.concat(problems, "\n")) end
    local type_names = {bevy_camera = true, bevy_light = true, bevy_window = true, ["wgpu-types"] = true}
    local via = {}
    for _, row in ipairs(server) do
        if type_names[row.name] then
            local label = row.name .. " v" .. row.version .. " via " .. row.parent.name .. " v" .. row.parent.version
            if not contains(via, label) then table.insert(via, label) end
        end
    end
    table.sort(via)
    return {server = server, client = client, client_control = control, type_only = via}
end

function protocol(server, client)
    local function valid(digest)
        return type(digest) == "string" and #digest == 64 and digest:match("^%x+$")
    end
    if not valid(server) or not valid(client) then raise("Missing or invalid protocol SHA-256.") end
    if server:upper() ~= client:upper() then raise("Client and server protocol digests differ.") end
end

-- The caller owns Cargo execution, evidence and exit status.
function cargo_arguments(role, target, offline)
    if (role ~= "client" and role ~= "server") or type(target) ~= "string"
            or not target:match("^[A-Za-z0-9_][A-Za-z0-9_%-]*$") then raise("Invalid role or Cargo target.") end
    local args = {"tree", "--locked", "-p", "wreckshop", "--target", target,
                  "--edges", "normal,build", "--prefix", "depth", "--format", "{p}|{f}"}
    if offline then table.insert(args, "--offline") end
    if role == "server" then
        table.insert(args, "--no-default-features")
        table.insert(args, "--features")
        table.insert(args, "server")
    end
    return args
end
