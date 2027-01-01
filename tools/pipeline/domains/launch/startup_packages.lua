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

local function linked(copy, check, backend)
    local experiences = path.join(copy, "experiences")
    local blank, target = path.join(experiences,"blank"), copy .. "-target"
    assert(os.isdir(copy) and not os.islink(copy) and os.isdir(experiences) and not os.islink(experiences) and
           os.isdir(blank) and not os.islink(blank) and not os.exists(target) and not os.islink(target),
           "startup directory-link fixture is not fresh")
    local original = ordinary(path.join(blank, profiles.manifest))
    local failure, cleanup, moved
    try {
        function ()
            os.mv(blank, target)
            moved = true
            assert(os.isdir(target) and not os.islink(target) and not os.exists(blank) and not os.islink(blank),
                   "startup directory-link target changed")
            if backend then
                backend.startup_package_junction(copy, target, blank)
            else
                os.ln(target, blank)
            end
            assert(os.islink(blank) and os.isdir(blank) and
                   io.readfile(path.join(blank, profiles.manifest), binary) == original,
                   "startup directory link did not resolve to the fixture bytes")
            check()
        end,
        catch { function (err) failure = tostring(err) end }
    }
    if moved then
        try {
            function ()
                if os.islink(blank) then
                    if backend then
                        backend.remove_startup_package_junction(copy, target, blank)
                    else
                        os.rm(blank)
                    end
                end
                assert(not os.exists(blank) and not os.islink(blank), "startup link or unexpected original path remains")
                assert(os.isdir(target) and not os.islink(target) and
                       ordinary(path.join(target, profiles.manifest)) == original, "startup link target changed")
                os.mv(target, blank)
                assert(not os.exists(target) and not os.islink(target) and os.isdir(blank) and not os.islink(blank) and
                       ordinary(path.join(blank, profiles.manifest)) == original, "startup original was not restored")
            end,
            catch { function (err) cleanup = tostring(err) end }
        }
    end
    if cleanup then raise("%slink cleanup failed: %s", failure and (failure .. "\n") or "", cleanup) end
    if failure then raise("%s", failure) end
end

function exercise(root, work, spec, check, read_target)
    local copy = path.join(work, spec.id)
    local backend
    if spec.link and os.host() == "windows" then
        assert(type(read_target) == "function", "Missing verified Windows fixture target reader")
        local fixture = import("tools.pipeline.backends.windows.ancestry_fixture", {
            rootdir = root, anonymous = true, nocache = true
        })
        backend = fixture.with_target_reader(read_target)
        copy = path.normalize(copy)
    end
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
        linked(copy, function () check(copy) end, backend)
    else
        check(copy)
    end
end
