-- Independent synthetic inputs. The .exe files are inert labels for the Windows stage format.
local json = import("core.base.json", {anonymous = true})
local pcall = import("lib.lua.pcall", {anonymous = true})
local binary = {encoding = "binary"}
local revision = "0123456789abcdef0123456789abcdef01234567"
local module_path = ".data/exports/addons/rust/movement/addon.wasm"

local function refused(reason, operation)
    local ok, message = pcall(operation)
    if ok or not tostring(message):find(reason, 1, true) then
        raise("Expected refusal '%s', observed %s", reason, ok and "success" or tostring(message))
    end
end

local function write(file, data)
    local directory = path.directory(file)
    if not os.isdir(directory) then os.mkdir(directory) end
    io.writefile(file, data, binary)
end

local function temporarily(file, replace, action)
    local saved = io.readfile(file, binary)
    local ok, message = pcall(function()
        write(file, replace(saved))
        action()
    end)
    write(file, saved)
    if not ok then raise("%s", tostring(message)) end
end

local function make_stage(root)
    local subject = "experiences/movement/multiplayer"
    local run = "2026-12-28_12-00-00-pins-case"
    local stage = path.join(root, ".data/testing", subject, run, "stage")
    local roles = {client = ".data/build/live/client/wreckshop.exe",
                   server = ".data/build/live/server/wreckshop.exe",
                   worker = ".data/build/live/server/wreckshop-worker.exe"}
    local manifest = {schema = 1, subject = subject, run = run, roleTarget = "windows-x64",
                      projectRoots = {blank = "blank", movement = "movement"}, programs = {}, files = {}}
    for _, role in ipairs({"client", "server", "worker"}) do
        local name = roles[role]
        local data = "fixture-" .. role
        local file = path.join(root, name)
        write(file, data)
        table.insert(manifest.programs, {role = role, workspacePath = name,
                     length = #data, sha256 = hash.sha256(file):upper()})
    end
    local blank = {"experiences/blank/experience.toml", "experiences/blank/shared/profile.toml",
                   "experiences/blank/client/profile.toml", "experiences/blank/server/profile.toml"}
    local movement = {"experiences/movement/experience.toml", "experiences/movement/shared/profile.toml",
                      "experiences/movement/client/profile.toml", "experiences/movement/server/profile.toml",
                      "addons/rust/movement/addon.toml", "addons/rust/movement/client/profile.toml",
                      "addons/rust/movement/server/profile.toml", module_path}
    local function populate(project, names)
        for _, name in ipairs(names) do
            local data = "fixture " .. name
            local source = path.join(root, name)
            local relative = project .. "/" .. name
            write(source, data)
            write(path.join(stage, relative), data)
            table.insert(manifest.files, {path = relative, workspacePath = name,
                         length = #data, sha256 = hash.sha256(source):upper()})
        end
    end
    populate("blank", blank)
    populate("movement", blank)
    populate("movement", movement)
    local file = path.join(stage, "stage.json")
    write(file, json.encode(manifest))
    return stage, file, roles, manifest.files
end

local function source_case(pins, root, id, spec)
    if id == "source-rows" then
        local rows = pins.source_rows(root, table.concat(spec.status, "\0") .. "\0")
        assert(#rows == 2 and #spec.rows == 2)
        for i, expected in ipairs(spec.rows) do
            local actual = rows[i]
            assert(actual.Path == expected.path and actual.Status == expected.state and actual.Length == 1
                   and actual.Sha256 == expected.sha256, "Unexpected source row %d", i)
        end
    elseif id == "incomplete-status" or id == "deleted-source" or id == "missing-source" then
        local status = spec.status .. (spec.terminated and "\0" or "")
        refused(spec.refuse, function() pins.source_rows(root, status) end)
    elseif id == "reviewed-source" or id == "changed-source" then
        local function compare()
            pins.verify_source({Commit = revision, SourceSha256 = spec.observed}, revision, string.rep("A", 64))
        end
        if id == "changed-source" then refused(spec.refuse, compare) else
            compare()
            local function capture()
                return {Commit=revision,SourceSha256=spec.observed,
                        SourceInputs=pins.source_rows(root,"?? game/b.rs\0 M game/a.rs\0")}
            end
            local actual,reviewed = capture(),capture()
            pins.verify_session_source(actual,reviewed)
            reviewed.SourceInputs[1].Status = "??"
            refused("Reviewed source row differs",function() pins.verify_session_source(actual,reviewed) end)
            table.remove(reviewed.SourceInputs)
            refused("Reviewed source inventory differs",function() pins.verify_session_source(actual,reviewed) end)
        end
    elseif id == "public-schema-refused" then
        refused(spec.refuse, function() pins.public_identity({[spec.option] = spec.value}) end)
    else
        return false
    end
    return true
end

local function invert_low_bit(saved)
    local byte = saved:byte(1)
    return string.char(byte + (byte % 2 == 0 and 1 or -1)) .. saved:sub(2)
end

local function check_mutations(ctx, pins, spec, stage, files, verify, identity)
    assert(#files == 16 and #files == spec.file_count)
    local changed_count = 0
    for _, item in ipairs(files) do
        assert(not ctx.cancelled(), "cancelled")
        temporarily(path.join(stage, item.path), invert_low_bit, function()
            refused(spec.refuse, verify)
            local changed = item.path:match("^movement/") and spec.changed[item.workspacePath]
            if changed then
                changed_count = changed_count + 1
                refused(spec.stale_refusal, function() identity(2) end)
            end
            pins.verify_identity(identity(1), changed or spec.baseline)
        end)
    end
    assert(changed_count == 8, "Incomplete one-byte project vectors")
end

function check(ctx, row, spec, case_dir)
    local pins = import("tools.pipeline.domains.launch.pins", {rootdir = ctx.root, anonymous = true})
    local id = row.id
    write(path.join(case_dir, "game/a.rs"), "a")
    write(path.join(case_dir, "game/b.rs"), "b")
    if source_case(pins, case_dir, id, spec) then return true end

    local stage, manifest, roles, files = make_stage(case_dir)
    local function verify() return pins.verify_stage(case_dir, manifest, roles, "windows-x64") end
    local result = verify()
    local movement = path.join(stage, "movement")
    local function identity(schema)
        return pins.project_identity(movement, schema ~= 1 and result.Files or nil, schema)
    end
    if id == "complete-stage" then
        assert(#result.Files == spec.file_count and #result.Programs == spec.role_count)
        assert(result.ArtifactSha256.module == hash.sha256(path.join(case_dir, module_path)):upper())
    elseif id == "stock-identity" or id == "diagnostic-identity" then
        local observed = id == "stock-identity" and result.ProjectIdentity or identity(spec.schema)
        assert(observed.Schema == spec.schema and observed.TickHz == spec.tick_hz)
        pins.verify_identity(observed, spec.sha256)
    elseif id == "changed-tick-rate" then
        assert(result.ProjectIdentity.TickHz == 60 and spec.tick_hz == 59)
        refused(spec.refuse, function() pins.verify_identity(result.ProjectIdentity, spec.sha256) end)
    elseif id == "diagnostic-requires-stage" then
        refused(spec.refuse, function() pins.project_identity(movement, nil, spec.schema) end)
    elseif id == "unsupported-schema" then
        refused(spec.refuse, function() identity(spec.schema) end)
    elseif id == "changed-staged-byte" then
        check_mutations(ctx, pins, spec, stage, files, verify, identity)
    elseif id == "raw-definition-bytes" then
        temporarily(path.join(movement, "experiences/movement/experience.toml"), function()
            local data = {}
            for _, byte in ipairs(spec.bytes) do table.insert(data, string.char(byte)) end
            return table.concat(data)
        end, function() pins.verify_identity(identity(1), spec.sha256) end)
    elseif id == "pin-data-roundtrip" then
        local pin_file = path.join(case_dir, "review.pins.json")
        local rows = pins.source_rows(case_dir, "?? game/b.rs\0 M game/a.rs\0")
        pins.write_data(pin_file, {Commit = revision, SourceInputs = rows, ArtifactSha256 = result.ArtifactSha256,
                                   Text = spec.text, Empty = json.mark_as_array({})})
        local loaded = pins.read_data(pin_file)
        assert(loaded.Commit == revision and #loaded.SourceInputs == spec.source_count
               and loaded.ArtifactSha256.client == result.ArtifactSha256.client and loaded.Text == spec.text
               and json.is_marked_as_array(loaded.Empty) and #loaded.Empty == 0, "Pin JSON round trip differs")
    elseif id == "changed-client" or id == "changed-module" then
        local file = id == "changed-client" and path.join(case_dir, roles.client) or path.join(movement, module_path)
        temporarily(file, function() return spec.replacement end, function() refused(spec.refuse, verify) end)
    elseif id == "unexpected-stage-entry" then
        assert(spec.extra == "blank/extra.txt")
        os.mkdir(path.join(stage,spec.extra))
        refused(spec.refuse, verify)
        os.rmdir(path.join(stage,spec.extra))
        write(path.join(stage, spec.extra), "unexpected")
        refused(spec.refuse, verify)
    else
        raise("Unknown pin behavior %s", id)
    end
    return true
end
