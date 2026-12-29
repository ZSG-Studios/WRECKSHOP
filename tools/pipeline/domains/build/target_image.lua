-- Fixtures are byte strings, never loaded by the operating system.
local kernel, crt = "kernel32.dll", "api-ms-win-crt-runtime-l1-1-0.dll"
local legacy = "lib" .. "g" .. "cc_s_seh-1.dll"
local function runtime(extra)
    local result = {kernel, crt}
    for _, item in ipairs(extra or {}) do table.insert(result, item) end
    return result
end

local function le(value, size)
    local out = ""
    for _ = 1, size do out = out .. string.char(value % 256); value = math.floor(value / 256) end
    return out
end
local function patch(image, offset, data)
    return image:sub(1, offset) .. data .. image:sub(offset + #data + 1)
end

local function image(imports, delayed, flags, stack, machine)
    local bytes = string.rep("\0", 4096)
    local function put(offset, value, size) bytes = patch(bytes, offset, le(value, size or 4)) end
    put(0, 0x5a4d, 2); put(0x3c, 0x40); put(0x40, 0x4550)
    put(0x44, machine or 0x8664, 2); put(0x46, 1, 2); put(0x54, 240, 2); put(0x56, 0x22, 2)
    put(0x58, 0x20b, 2); put(0x78, 0x1000); put(0x7c, 0x200); put(0x90, 0x2000)
    put(0x94, 0x200); put(0x9c, 3, 2); put(0x9e, flags or 0x8160, 2)
    put(0xa0, stack or 0x800000, 8); put(0xc4, 16)
    put(0x150, 0xe00); put(0x154, 0x1000); put(0x158, 0xe00); put(0x15c, 0x200); put(0x16c, 0x40000040)
    local names = 0x600
    local function directory(at, start, step, field, libraries)
        if not libraries or #libraries == 0 then return end
        put(at, start + 0xe00); put(at + 4, (#libraries + 1) * step)
        for _, library in ipairs(libraries) do
            if step == 32 then put(start, 1) end
            put(start + field, names + 0xe00)
            bytes = patch(bytes, names, library)
            start, names = start + step, names + #library + 1
        end
    end
    directory(0xd0, 0x200, 20, 12, imports)
    directory(0x130, 0x400, 32, 4, delayed)
    return bytes
end

local function expect(actual, expected)
    table.sort(actual); table.sort(expected)
    assert(#actual == #expected and table.concat(actual, "\n") == table.concat(expected, "\n"),
           "expected [" .. table.concat(expected, ", ") .. "], observed [" .. table.concat(actual, ", ") .. "]")
end

function check(ctx, row, spec, case_dir)
    local pe = import("tools.pipeline.domains.build.target_pe", {rootdir = ctx.root, anonymous = true})
    if spec.artifact then
        local build = import("tools.pipeline.core.build", {rootdir = ctx.root, anonymous = true})
        local env = build.env(ctx)
        env.signature_work = case_dir
        assert(env.target_triple == "x86_64-pc-windows-gnullvm" and type(env.binding.system_library) == "function",
               "this image contract checks Windows x64")
        expect(pe.installed(ctx, env, spec.artifact .. env.exe_suffix), spec.expected)
        return true
    end
    local binaries, sources = {}, {}
    local fs = {images = binaries, overrides = {},
        system = function(name) return name == kernel or name == "user32.dll" or name == "version.dll" end,
        matches = function(name, contents) return sources[name] == contents end}
    local function observe(expected, file)
        expect(pe.findings(fs, file or "a.exe"), expected)
    end
    local function library(name, imports, flags)
        binaries[name] = image(imports, nil, flags)
        sources[name] = binaries[name]
    end
    local name, id = spec.library, row.id
    if id == "program-own-library" then
        binaries["a.exe"] = image(runtime({name}))
        observe(spec.expected[1])
        library(name, runtime())
        observe(spec.expected[2])
        library(name, {kernel, "msvcrt.dll"}, 0x8140)
        observe(spec.expected[3])
    elseif id == "program-libraries-beside" then
        binaries["a.exe"] = image(runtime({spec.steam, spec.engine}))
        library(spec.engine, runtime({spec.rust}))
        library(spec.rust, {kernel}, 0x8120)
        library(spec.steam, {kernel, spec.steam}, 0x8120)
        observe(spec.expected[1])
        binaries[spec.rust] = nil
        observe(spec.expected[2])
    elseif id == "program-unknown-library" then
        binaries["a.exe"] = image(runtime({spec.missing}), spec.delayed)
        binaries[spec.child] = image({spec.nested})
        binaries["b.exe"] = image(runtime({spec.child}))
        observe(spec.expected[1]); observe(spec.expected[2], "b.exe")
    elseif id == "program-windows-name-beside" then
        binaries["a.exe"] = image(runtime({name}))
        observe(spec.expected[1])
        binaries[name] = image({legacy, spec.nested})
        observe(spec.expected[2])
    elseif id == "program-unusable-library" then
        binaries["a.exe"] = image(runtime({name}))
        library(name, {})
        observe(spec.expected[1])
        for _, contents in ipairs(spec.corrupt) do binaries[name] = contents; observe(spec.expected[2]) end
        binaries[name] = sources[name]:sub(1, spec.cut)
        observe(spec.expected[2])
        binaries[name] = image({}, nil, nil, nil, spec.machine)
        observe(spec.expected[3])
    elseif spec.offsets then
        assert(#spec.offsets >= 2, "missing import directory fixtures")
        for _, offset in ipairs(spec.offsets) do
            if id == "program-imports-outside-file" then
                binaries["b.dll"] = patch(image({kernel}, {"user32.dll"}), offset, le(spec.value, 4))
                binaries["a.exe"] = image(runtime({"b.dll"}))
                observe(spec.expected[1]); observe(spec.expected[2], "b.dll")
            else
                local zero = spec.value == 0
                local base = image(runtime(zero and {legacy} or {}), {zero and "msvcrt.dll" or "user32.dll"})
                binaries["a.exe"] = patch(base, offset, le(spec.value, 4))
                observe(spec.expected)
            end
        end
    elseif spec.libraries then
        binaries["a.exe"] = image(runtime(spec.libraries))
        for _, lib in ipairs(spec.libraries) do library(lib, runtime()) end
        observe({})
        for _, lib in ipairs(spec.libraries) do
            if spec.offset then
                local data = ""
                for _, byte in ipairs(spec.bytes) do data = data .. string.char(byte) end
                binaries[lib] = patch(binaries[lib], spec.offset, data)
            else binaries[lib] = image(runtime({"user32.dll"})) end
        end
        observe(spec.expected)
        if spec.action == "replace-and-remove-source" then
            for _, lib in ipairs(spec.libraries) do binaries[lib], sources[lib] = sources[lib], nil end
            observe(spec.expected)
        end
    elseif id == "program-library-unimported" then
        binaries["a.exe"] = image(runtime())
        library(name, runtime()); observe(spec.expected[1])
        binaries[name] = image({"user32.dll"})
        binaries[spec.unlisted] = image(runtime())
        observe(spec.expected[2])
    else
        local imports = runtime(spec.extra)
        if spec.runtime == "legacy" then table.insert(imports, legacy) end
        if spec.runtime == "stale" then imports = {kernel, "msvcrt.dll"} end
        if name then table.insert(imports, name); binaries[name] = image(runtime()) end
        if spec.folder then table.insert(fs.overrides, spec.folder) end
        binaries["a.exe"] = image(imports, spec.delayed, spec.flags, spec.stack)
        observe(spec.expected)
    end
    return true
end
