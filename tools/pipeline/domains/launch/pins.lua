-- Portable data-only checks for a supplied source snapshot and ordinary movement stage.
-- The caller owns source capture, role publication and selection of a reviewed target.
local bytes = import("core.base.bytes", {anonymous = true})
local data = import("data",{rootdir=path.join(os.scriptdir(),"../../core"),anonymous=true})
local json = import("core.base.json", {anonymous = true})
local binary = {encoding = "binary"}
local routing = import("trial_routing",{rootdir=os.scriptdir(),anonymous=true})
local module_path = ".data/exports/addons/rust/movement/addon.wasm"
local definitions = {
    "experiences/movement/experience.toml",
    "experiences/movement/shared/profile.toml",
    "experiences/movement/client/profile.toml",
    "experiences/movement/server/profile.toml",
    "addons/rust/movement/addon.toml",
    "addons/rust/movement/client/profile.toml",
    "addons/rust/movement/server/profile.toml"
}

local function digest(data)
    return hash.sha256(bytes(data)):upper()
end

local function hex_bytes(value)
    assert(#value == 64 and value:match("^%x+$"), "Invalid SHA-256")
    return (value:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end))
end

local function little_endian(n, width)
    local result = {}
    for i = 1, width do
        result[i] = string.char(n % 256)
        n = math.floor(n / 256)
    end
    assert(n == 0, "Movement identity field overflow")
    return table.concat(result)
end

local function ordinary(file)
    if not os.exists(file) then raise("Cannot find path %s", file) end
    if os.islink(file) or not os.isfile(file) then raise("Expected an ordinary file: %s", file) end
end

local function identify_file(file, role_image_hash)
    ordinary(file)
    local length = os.filesize(file)
    local sha256
    if role_image_hash then
        sha256 = role_image_hash(file)
        assert(type(sha256) == "string" and #sha256 == 64 and sha256:match("^[0-9A-F]+$"),
               "Invalid role image SHA-256")
    else
        sha256 = hash.sha256(file):upper()
    end
    return {length = length, sha256 = sha256}
end

function file_identity(file)
    return identify_file(file)
end

local function relative_file(name)
    return type(name) == "string" and #name > 0 and not name:find("[\\:\r\n%z]")
        and not name:match("^/") and not name:match("/$") and not name:find("//", 1, true)
        and not ("/" .. name .. "/"):match("/%.%.?/")
end

-- Git status --porcelain=v1 -z --no-renames, supplied by the source owner.
function source_rows(root, status)
    assert(type(status) == "string", "Expected source status bytes")
    if status ~= "" and status:sub(-1) ~= "\0" then raise("Incomplete NUL-delimited Git status.") end
    local states, paths, rows = {}, {}, {}
    for entry in status:gmatch("([^%z]*)%z") do
        local state, name = entry:match("^(..) ([^\r\n]+)$")
        if not state then raise("Malformed Git status entry.") end
        if (state ~= "??" and (not state:match("^[AM ][AM ]$") or state == "  ")) or not relative_file(name) then
            raise("Missing, conflicted or unsupported product input: %s %s", state, name)
        end
        assert(not states[name], "Duplicate source path %s", name)
        states[name] = state
        table.insert(paths, name)
    end
    table.sort(paths)
    for _, name in ipairs(paths) do
        local observed = file_identity(path.join(root, name))
        table.insert(rows, {Path = name, Status = states[name], Length = observed.length, Sha256 = observed.sha256})
    end
    return rows
end

function verify_source(observed, revision, expected)
    if observed.Commit ~= revision or observed.SourceSha256 ~= expected:upper() then
        raise("The current revision or product inputs differ from the reviewed source capture.")
    end
end

function verify_session_source(observed, reviewed)
    verify_source(observed,reviewed.Commit,reviewed.SourceSha256)
    local rows = reviewed.SourceInputs
    assert(data.is_array(rows) and data.is_array(observed.SourceInputs) and
           #rows == #observed.SourceInputs,"Reviewed source inventory differs")
    for i,entry in ipairs(observed.SourceInputs) do
        local row = rows[i]
        assert(data.is_object(row) and row.Path == entry.Path and row.Status == entry.Status and
               row.Length == entry.Length and row.Sha256 == entry.Sha256,"Reviewed source row differs")
    end
end

-- Bind the portable producer and the outcome reader actually used by LaneLimit.
function lane_inputs(root)
    local dir = path.join(root,"tools/pipeline/domains/daybreak")
    local plan = file_identity(path.join(dir,"plan.lua"))
    local reader = file_identity(path.join(dir,"outcomes.lua"))
    assert(plan.length > 0 and reader.length > 0,"Missing LaneLimit planner or outcome reader")
    return plan.sha256,reader.sha256
end

local function unique_record(rows, key, value)
    local match
    for _, row in ipairs(rows) do
        if row[key] == value then
            if match then return nil end
            match = row
        end
    end
    return match
end

local function check_verified(verified, name, length, sha)
    if verified then
        local row = unique_record(verified, "Path", "movement/" .. name)
        if not row or row.Length ~= length or row.Sha256 ~= sha then
            if name == module_path then raise("Staged Rust movement module changed after verification.") end
            raise("Staged project definition changed after verification: %s", name)
        end
    end
end

-- Lengths are in octets. The module contributes the digest bytes, not their hex text.
function project_identity(movement_root, verified, schema, trial)
    if schema == nil then schema = 1 end
    if schema == 2 and (not verified or #verified == 0) then
        raise("Diagnostic schema 2 requires verified stage files.")
    end
    if trial then
        assert((schema == 3 or schema == 4) and (schema == trial.projectSchema or schema == trial.mismatchSchema)
            and verified and #verified == 16 and trial.feature == "gameplay-trial" and trial.finalOffset == 57,
            "Trial schemas require explicit trial routing and verified stage files.")
    elseif schema ~= 1 and schema ~= 2 then raise("Schema requires explicit trial routing.") end
    local parts = {"wreckshop.movement\0", little_endian(schema, 4), little_endian(60, 4)}
    local function append(data)
        table.insert(parts, little_endian(#data, 8))
        table.insert(parts, data)
    end
    append("movement")
    for _, name in ipairs(definitions) do
        local location = path.join(movement_root, name)
        ordinary(location)
        local data = io.readfile(location, binary)
        assert(#data > 0, "Empty staged project definition: %s", name)
        check_verified(verified, name, #data, digest(data))
        append(data)
    end
    append("movement-rust")
    append("0.1.0")
    local module = file_identity(path.join(movement_root, module_path))
    assert(module.length > 0, "Empty staged Rust movement module.")
    check_verified(verified, module_path, module.length, module.sha256)
    table.insert(parts, hex_bytes(module.sha256))
    return {Schema = schema, TickHz = 60, ProtocolSha256 = digest(table.concat(parts))}
end

function verify_identity(observed, expected)
    if observed.ProtocolSha256 ~= expected:upper() then
        raise("Staged movement project identity differs from the reviewed protocol SHA-256.")
    end
end

-- The public identity route accepts ordinary stage inputs only.
function public_identity(inputs)
    for key in pairs(inputs) do
        if key ~= "movement_root" and key ~= "verified_files" then
            raise("Unexpected public identity option: %s", key)
        end
    end
    return project_identity(inputs.movement_root, inputs.verified_files, 1)
end

local function stage_files()
    local rows = {}
    local function add(project, name)
        table.insert(rows, {path = project .. "/" .. name, workspacePath = name})
    end
    for _, project in ipairs({"blank", "movement"}) do
        for _, file in ipairs({"experience.toml", "shared/profile.toml", "client/profile.toml", "server/profile.toml"}) do
            add(project, "experiences/blank/" .. file)
        end
    end
    for _, name in ipairs(definitions) do add("movement", name) end
    add("movement", module_path)
    return rows
end

function check_layout(stage, files)
    local directories = {[""] = {["stage.json"] = false}}
    for _, file in ipairs(files) do
        local parent = ""
        for name in file.path:gmatch("([^/]+)/") do
            directories[parent][name] = true
            parent = parent == "" and name or parent .. "/" .. name
            directories[parent] = directories[parent] or {}
        end
        directories[parent][path.filename(file.path)] = false
    end
    for relative, expected in pairs(directories) do
        local folder = path.join(stage, relative)
        if os.islink(folder) or not os.isdir(folder) then raise("Expected an ordinary staged directory: %s", relative) end
        local children = os.filedirs(path.join(folder, "*"),{hidden=true})
        local count = 0
        for _ in pairs(expected) do count = count + 1 end
        if #children ~= count then raise("Unexpected staged contents: %s", relative) end
        for _, child in ipairs(children) do
            local kind = expected[path.filename(child)]
            if kind == nil or os.islink(child) or (kind and not os.isdir(child)) or (not kind and not os.isfile(child)) then
                raise("Unexpected staged entry: %s", child)
            end
        end
    end
end

local function verify_stage_at(root, manifest_path, roles, target, trial, stage_name, role_image_hash, compact_sha)
    assert(role_image_hash == nil or type(role_image_hash) == "function", "Expected a role image hash function")
    local stage = path.directory(manifest_path)
    local run = path.directory(stage)
    local subject = "experiences/movement/multiplayer"
    if path.directory(run) ~= path.join(root, ".data/testing", subject)
            or path.filename(stage) ~= stage_name or path.filename(manifest_path) ~= "stage.json" then
        raise("Use the existing stage.json of an owned primary multiplayer run.")
    end
    ordinary(manifest_path)
    local raw = io.readfile(manifest_path, binary)
    local manifest = data.decode(raw,"stage.json")
    assert(data.is_object(manifest) and data.is_array(manifest.programs) and data.is_array(manifest.files),
           "Expected an ordinary stage inventory")
    if manifest.schema ~= 1 or manifest.subject ~= subject or manifest.run ~= path.filename(run)
            or type(target) ~= "string" or target == "" or manifest.roleTarget ~= target
            or manifest.projectRoots.blank ~= "blank" or manifest.projectRoots.movement ~= "movement" then
        raise("Unexpected live stage identity.")
    end
    assert(manifest.compactRolePublicationSha256 == compact_sha and (compact_sha == nil or
           (not trial and type(compact_sha) == "string" and #compact_sha == 64 and compact_sha:match("^[0-9A-F]+$"))),
           "Stage compact role publication differs from explicit selection")
    if trial then assert(routing.integer_tokens(raw), "Trial stage requires integer schema and offsets") end
    assert(routing.check_stage(manifest,trial))
    local artifacts, programs, files = {}, {}, {}
    for _, role in ipairs({"client", "server", "worker"}) do
        local name = roles[role]
        assert(relative_file(name), "Expected a workspace-relative %s path", role)
        local row = unique_record(manifest.programs, "role", role)
        if role_image_hash and (not row or row.workspacePath ~= name) then
            raise("Built %s artifact differs from the staged identity.", role)
        end
        local image = identify_file(path.join(root, name), role_image_hash)
        if not row or row.workspacePath ~= name or image.length <= 0
                or row.length ~= image.length or row.sha256 ~= image.sha256 then
            raise("Built %s artifact differs from the staged identity.", role)
        end
        artifacts[role] = image.sha256
        table.insert(programs, {Role = role, Path = name, Length = image.length, Sha256 = image.sha256})
    end
    if #manifest.programs ~= #programs then raise("Unexpected stage role entries.") end
    local expected = stage_files()
    check_layout(stage, expected)
    for _, file in ipairs(expected) do
        local row = unique_record(manifest.files, "path", file.path)
        local current = file_identity(path.join(stage, file.path))
        local original = file_identity(path.join(root, file.workspacePath))
        if not row or row.workspacePath ~= file.workspacePath or current.length <= 0 or row.length ~= current.length
                or row.sha256 ~= current.sha256 or original.sha256 ~= current.sha256 then
            raise("Staged input differs from its recorded or current source: %s", file.path)
        end
        if file.workspacePath == module_path then artifacts.module = current.sha256 end
        table.insert(files, {Path = file.path, Length = current.length, Sha256 = current.sha256})
    end
    local movement = path.join(stage,"movement")
    local identity = trial and project_identity(movement,files,trial.projectSchema,trial)
        or public_identity({movement_root=movement,verified_files=files})
    local original_sha = digest(raw)
    if #manifest.files ~= #files or file_identity(manifest_path).sha256 ~= original_sha then
        raise("Unexpected or changed stage manifest.")
    end
    return {RunPath = run, ManifestSha256 = original_sha, ArtifactSha256 = artifacts, Programs = programs,
            Files = files, ProjectIdentity = identity, PrivateHelper = manifest.privateHelper}
end

-- Role paths are supplied as workspace-relative names by the platform owner.
-- A prepared caller may supply its scoped full-file hash for those images.
function verify_stage(root, manifest_path, roles, target, trial, role_image_hash, compact_sha)
    return verify_stage_at(root, manifest_path, roles, target, trial, "stage", role_image_hash, compact_sha)
end

-- Only the stage writer verifies a pending tree, while it holds the run claim.
function verify_pending_stage(root, manifest_path, roles, target, trial, compact_sha)
    local stage_name = path.filename(path.directory(manifest_path))
    local suffix = stage_name:match("^stage%-pending%-([0-9a-f]+)$")
    assert(suffix and #suffix == 32, "expected an owned pending stage name")
    return verify_stage_at(root, manifest_path, roles, target, trial, stage_name, nil, compact_sha)
end

function write_data(file, value)
    io.writefile(file, json.encode(value, {pure = true}), binary)
end

function read_data(file)
    ordinary(file)
    return json.decode(io.readfile(file, binary), {pure = true})
end
