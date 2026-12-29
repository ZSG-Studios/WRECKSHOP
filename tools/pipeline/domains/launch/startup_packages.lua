-- Only touch the per-case copies. Byte counts include the original line endings.
local binary = {encoding = "binary"}
local profiles = {
    manifest = "experience.toml", shared = "shared/profile.toml",
    client = "client/profile.toml", server = "server/profile.toml"
}

local function ordinary(file)
    assert(os.isfile(file) and not os.islink(file), "missing or linked fixture file %s", file)
    return io.readfile(file, binary)
end

local function edit(folder, profile, old, new)
    local file = path.join(folder, assert(profiles[profile], "unknown package profile"))
    local text, count = ordinary(file):replace(old, new, {plain = true})
    assert(count > 0, "fixture edit found no %s in %s", old, file)
    io.writefile(file, text, binary)
end

local function resize(folder, size)
    local file = path.join(folder, profiles.manifest)
    local text = ordinary(file) .. "#"
    assert((size == 65536 or size == 65537) and #text <= size, "invalid manifest boundary")
    io.writefile(file, text .. string.rep("x", size - #text), binary)
    assert(#ordinary(file) == size, "fixture is not %d bytes", size)
end

local function modify(experiences, blank, spec)
    if spec.mode ~= nil then
        for _, profile in ipairs({"manifest", "shared"}) do
            edit(blank, profile, 'game_mode = "none"', 'game_mode = "' .. spec.mode .. '"')
        end
    end
    if spec.omit_mode then edit(blank, "manifest", 'game_mode = "none"', "") end
    if spec.shared_mode then edit(blank, "shared", '"none"', '"' .. spec.shared_mode .. '"') end
    if spec.addon then
        for _, profile in ipairs(spec.profiles) do
            edit(blank, profile, "addons = []", 'addons = ["' .. spec.addon .. '"]')
        end
    end
    if spec.client_realm then edit(blank, "client", '"client"', '"' .. spec.client_realm .. '"') end
    if spec.omit_server then
        local file = path.join(blank, profiles.server)
        ordinary(file)
        os.rm(file)
        assert(not os.exists(file), "server profile still exists")
    end
    if spec.copy_to then
        assert(spec.copy_to == "reserved" or spec.copy_to == "second", "unknown experience copy")
        local destination = path.join(experiences, spec.copy_to)
        assert(not os.exists(destination) and not os.islink(destination), "experience copy already exists")
        os.cp(blank, destination)
        edit(destination, "manifest", 'id = "blank"', 'id = "' .. spec.copy_id .. '"')
    end
    if spec.manifest_bytes then resize(blank, spec.manifest_bytes) end
    if spec.guest_free then
        local movement = path.join(experiences, "movement")
        for _, profile in ipairs({"manifest", "shared"}) do
            edit(movement, profile, 'game_mode = "movement"', 'game_mode = "none"')
        end
        for _, profile in ipairs({"manifest", "client", "server"}) do
            edit(movement, profile, 'addons = ["movement-rust"]', "addons = []")
        end
    end
end

local function linked(blank, target, check)
    local original = ordinary(path.join(blank, profiles.manifest))
    assert(not os.exists(target) and not os.islink(target), "linked package target already exists")
    os.mv(blank, target)
    os.ln(target, blank)
    local failure, cleanup
    try {
        function ()
            assert(os.islink(blank) and os.isdir(blank), "directory link was not created")
            check()
        end,
        catch { function (err) failure = tostring(err) end }
    }
    -- Never remove a directory in place of a link. Keep the target for inspection.
    try {
        function ()
            assert(os.islink(blank), "package link missing during cleanup")
            os.rm(blank)
            assert(not os.islink(blank) and not os.exists(blank), "package link remains")
            assert(ordinary(path.join(target, profiles.manifest)) == original, "package link target changed")
        end,
        catch { function (err) cleanup = tostring(err) end }
    }
    if cleanup then raise("%slink cleanup failed: %s", failure and (failure .. "\n") or "", cleanup) end
    if failure then raise("%s", failure) end
end

function exercise(root, work, spec, check)
    local copy = path.join(work, spec.id)
    assert(not os.exists(copy) and not os.islink(copy), "package directory exists")
    os.mkdir(copy)
    for _, folder in ipairs({"experiences", "addons"}) do
        os.cp(path.join(root, folder), path.join(copy, folder))
    end
    local experiences = path.join(copy, "experiences")
    local blank = path.join(experiences, "blank")
    assert(not os.exists(path.join(experiences, "sandbox")), "sandbox files are present")
    modify(experiences, blank, spec)
    if spec.link then
        linked(blank, copy .. "-target", function () check(copy) end)
    else
        check(copy)
    end
end
