-- Normal runtime edges only. Apply exactly the same classifier to the real
-- game graph (N3) and the headless library (G1).
local json = import("core.base.json", {anonymous = true})
local banned = {
    bevy_render = true, bevy_window = true, bevy_winit = true, bevy_asset = true,
    bevy_scene = true, bevy_world_serialization = true, bevy_reflect = true,
    bevy_audio = true, bevy_replicon = true, naga = true, winit = true, ash = true,
    serde = true, toml = true, wreckshop = true, ["wreckshop-worker"] = true,
    duckdb = true, ["libduckdb-sys"] = true, rusqlite = true, ["libsqlite3-sys"] = true
}

local function forbidden(name)
    if banned[name] then return true end
    for _, prefix in ipairs({"bevy_rapier", "wgpu", "wasmtime", "cranelift", "lightyear", "rapier", "steamworks"}) do
        if name:sub(1, #prefix) == prefix then return true end
    end
    return false
end

local function graph(ctx, text, package)
    local found, packages, blocked = false, {}, {}
    text = text:gsub("\r\n", "\n"):gsub("\n$", "")
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local row = line:gsub(" %(%*%)$", "")
        local name, version, origin = row:match("^(%S+) v(%S+)(.*)$")
        assert(name and (origin == "" or origin:match("^ %(.+%)$")), "unreadable cargo tree row " .. line)
        local key = name .. " " .. version
        if name == package then found = true end
        if forbidden(name) then blocked[name] = true end
        if origin ~= "" then
            origin = origin:sub(3, -2)
            if package == "wreckshop-world" then
                assert(path.is_absolute(origin), "unexpected package origin " .. origin)
                local rel = path.relative(path.absolute(origin), ctx.root):gsub("\\", "/")
                assert(rel == "game/shared/world" or rel:match("^engine/bevy/crates/.+"),
                       "path dependency " .. name .. " at " .. rel)
            end
        end
        assert(not packages[key] or packages[key] == origin, "conflicting origins for " .. key)
        packages[key] = origin
    end
    assert(found, "missing graph root " .. package)
    return packages, blocked
end

local function dependencies(text)
    local deps
    for _, item in ipairs(json.decode(text).packages) do
        if item.name == "wreckshop-world" then
            assert(not deps, "multiple wreckshop-world manifests")
            deps = item.dependencies
        end
    end
    assert(deps and #deps == 4, "expected four direct world dependencies")
    local names = {}
    for _, dep in ipairs(deps) do
        assert(dep.uses_default_features == false, dep.name .. " enables default features")
        table.insert(names, dep.name)
    end
    table.sort(names)
    assert(table.concat(names, ",") == "bevy_app,bevy_ecs,bevy_tasks,bevy_transform",
           "unexpected direct dependencies " .. table.concat(names, ","))
    return names
end

function check(ctx, common, spec, inputs)
    local text = common.checked(ctx, "cargo", {"tree", "--locked", "--offline", "--frozen", "-p", spec.package,
        "-e", "normal,no-proc-macro", "--prefix", "none", "--format", "{p}"}, spec.id .. "-tree")
    local packages, blocked = graph(ctx, text, spec.package)
    local evidence = {packages = packages, forbidden = blocked}
    if spec.code == "0A-N3" then
        assert(blocked.bevy_render and blocked.wgpu, "game graph did not trip both bevy_render and wgpu guards")
    else
        for name in pairs(blocked) do raise("forbidden package %s", name) end
        local metadata = common.checked(ctx, "cargo",
            {"metadata", "--locked", "--offline", "--frozen", "--no-deps", "--format-version", "1"},
            spec.id .. "-metadata")
        evidence.direct = dependencies(metadata)
        local count = 0
        for file in pairs(inputs) do
            if file:match("^game/shared/world/") then
                assert(not ctx.cancelled(), "world source scan cancelled")
                count = count + 1
                local body = io.readfile(path.join(ctx.root, file)):gsub("\\", "/")
                for _, word in ipairs({"sdk", "addons", "experiences"}) do
                    assert(not body:find("%f[%w_]" .. word .. "/"), file .. " names a creator path")
                end
            end
        end
        assert(count > 0, "world source set is empty")
        evidence.files = count
    end
    return evidence
end
