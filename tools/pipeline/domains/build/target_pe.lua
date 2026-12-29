-- Read PE metadata without loading code. All offsets are zero-based.
local function uint(s, at, width)
    if not at or at < 0 or at + width > #s then return nil end
    local value = 0
    for i = at + width, at + 1, -1 do value = value * 256 + s:byte(i) end
    return value
end

function read(image)
    if image:sub(1, 2) ~= "MZ" then return nil end
    local pe = uint(image, 60, 4)
    if not pe or uint(image, pe, 4) ~= 0x4550 then return nil end
    local opt, size = pe + 24, uint(image, pe + 20, 2)
    if not size or opt + size > #image then return nil end
    local magic = uint(image, opt, 2)
    if magic ~= 0x20b and magic ~= 0x10b then return nil end
    local wide = magic == 0x20b
    local directories = opt + (wide and 112 or 96)
    if directories > opt + size then return nil end
    local count = uint(image, directories - 4, 4)
    if directories + count * 8 > opt + size then return nil end
    local sections = {}
    for i = 0, uint(image, pe + 6, 2) - 1 do
        local at = opt + size + i * 40
        if at + 40 > #image then return nil end
        local section = {base = uint(image, at + 12, 4), offset = uint(image, at + 20, 4),
                         size = uint(image, at + 16, 4), virtual = uint(image, at + 8, 4)}
        if section.offset + section.size > #image then return nil end
        table.insert(sections, section)
    end
    local function locate(address)
        if not address or address >= 0x80000000 then return nil end
        for _, section in ipairs(sections) do
            local position = address - section.base
            if position >= 0 and position < math.min(section.size, section.virtual) then
                return section.offset + position, section.offset + math.min(section.size, section.virtual)
            end
        end
    end
    local imports = {}
    -- An address is actionable even when the corresponding size is zero.
    for _, descriptor in ipairs({{1, 20, 12}, {13, 32, 4}}) do
        local index, stride, field = descriptor[1], descriptor[2], descriptor[3]
        local address = index < count and uint(image, directories + index * 8, 4) or 0
        if address ~= 0 then
            local at, limit = locate(address)
            if not at then return nil end
            while true do
                if at + stride > limit then return nil end
                local name = uint(image, at + field, 4)
                if name == 0 then break end
                local start, stop = locate(name)
                if not start then return nil end
                local ending = image:find("\0", start + 1, true)
                if not ending or ending > stop or ending == start + 1 then return nil end
                table.insert(imports, image:sub(start + 1, ending - 1):lower())
                at = at + stride
            end
        end
    end
    return {machine = uint(image, pe + 4, 2), flags = uint(image, opt + 70, 2),
            stack = uint(image, opt + 72, wide and 8 or 4), imports = imports}
end

local function forbidden(name)
    for _, prefix in ipairs({"lib" .. "g" .. "cc", "lib" .. "stdc++", "lib" .. "winpthread",
                             "libunwind", "libc++", "vcruntime", "msvcp", "msvcr", "concrt"}) do
        if name:sub(1, #prefix) == prefix then return true end
    end
end

function findings(fs, entry)
    local seen, issues = {}, {}
    local function add(file, reason) table.insert(issues, file .. ":" .. reason) end
    local function provenance(name)
        if name == "bevy_dylib.dll" or name == "steam_api64.dll" or name:match("^std%-%x+%.dll$") then
            if not fs.matches(name, fs.images[name]) then add(name, "different") end
        else add(name, "unknown") end
    end
    local function visit(name, parent_machine, strict)
        local image = read(fs.images[name] or "")
        if not image then add(name, "damaged"); return end
        if parent_machine and image.machine ~= parent_machine then add(name, "machine-mismatch"); return end
        local runtime = false
        for _, lib in ipairs(image.imports) do
            if lib == "ucrtbase.dll" or lib:match("^api%-ms%-win%-crt%-") then runtime = true end
            if forbidden(lib) then
                add(name, "imports-" .. (lib:match("^libg") and "legacy" or lib))
            elseif fs.images[lib] then
                if not seen[lib] then
                    seen[lib] = true
                    provenance(lib)
                    visit(lib, image.machine, lib == "bevy_dylib.dll")
                end
            elseif not lib:match("^api%-ms%-win%-") and not lib:match("^ext%-ms%-win%-") and not fs.system(lib) then
                add(name, "lacks-" .. lib)
            end
        end
        if strict then
            if not runtime then add(name, "missing-ucrt") end
            if math.floor(image.flags / 32) % 4 ~= 3 or math.floor(image.flags / 256) % 2 ~= 1 then
                add(name, string.format("flags-%x", image.flags))
            end
            if image.stack ~= 0x800000 then add(name, string.format("stack-%x", image.stack)) end
        end
    end
    if not read(fs.images[entry] or "") then return {entry .. ":damaged"} end
    visit(entry, nil, true)
    for name in pairs(fs.images) do
        if name:match("%.dll$") and not seen[name] then provenance(name) end
    end
    for _, name in ipairs(fs.overrides) do add(name, "override") end
    return issues
end

function installed(ctx, profile, entry)
    local files = import("tools.pipeline.domains.build.files", {rootdir = ctx.root, anonymous = true})
    local folder = path.join(profile.output, "debug")
    assert(not os.islink(folder), "linked image folder")
    local images, locations, overrides = {}, {}, {}
    for _, file in ipairs(os.files(path.join(folder, "*"), {hidden = true})) do
        local name = path.filename(file):lower()
        if name:match("%.dll$") or name == entry then
            assert(not os.islink(file) and not locations[name], "ambiguous program input " .. file)
            locations[name], images[name] = file, io.readfile(file, {encoding = "binary"})
        end
        if name:match("%.local$") then table.insert(overrides, name) end
    end
    for _, dir in ipairs(os.dirs(path.join(folder, "*"), {hidden = true})) do
        if dir:lower():match("%.local$") then table.insert(overrides, path.filename(dir)) end
    end
    local main = assert(read(assert(images[entry], "missing " .. entry)), "invalid " .. entry)
    assert(main.machine == 0x8664, "expected an x64 program")
    local function matches(name, bytes)
        local digest = files.digest(bytes)
        if name:match("^std%-") then
            local wanted = "lib/rustlib/" .. profile.target_triple .. "/lib/" .. name
            for line in io.readfile(path.join(profile.rust, ".record")):gmatch("[^\r\n]+") do
                local sha, file = line:match("^(%x+)  (.+)$")
                if sha and sha:upper() == digest and file:lower() == wanted then return true end
            end
            return false
        end
        local pattern
        if name == "steam_api64.dll" then
            local version = io.readfile(path.join(ctx.root, "Cargo.lock")):match('name = "steamworks%-sys"%s+version = "([^"]+)"')
            assert(version and version:match("^[%w%+%.%-]+$"), "missing steamworks-sys pin")
            pattern = path.join(profile.data, "cache/cargo/registry/src/*/steamworks-sys-" .. version,
                                "lib/steam/redistributable_bin/win64", name)
        else
            pattern = path.join(folder, "build/bevy_dylib/*/out", name)
        end
        for _, file in ipairs(os.files(pattern)) do if files.file_hash(file) == digest then return true end end
        return false
    end
    local verified = {}
    local function system(name)
        assert(name:match("^[%w_%-][%w_.%-]*%.dll$"), "invalid imported library name")
        assert(not ctx.cancelled(), "cancelled during OS signature verification")
        if verified[name] == nil then verified[name] = profile.binding.system_library(profile, name) == true end
        return verified[name]
    end
    assert(system("kernel32.dll"), "Windows OS signature control failed")
    assert(not system("wreckshop-absent-" .. hash.uuid4() .. ".dll"), "missing system library was accepted")
    return findings({images = images, overrides = overrides, matches = matches, system = system}, entry)
end
