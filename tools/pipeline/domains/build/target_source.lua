-- Source-only checks do not start the toolchain. Patterns classify literal names,
-- while reviewed exceptions match a whole trimmed line in a specific file.
local json = import("core.base.json", {anonymous = true})
local triplet = "x86_64-pc-windows-gnullvm"
local legacy = triplet:sub(1, -5)
local component = "rust-" .. "min" .. "gw"
local function rejected(text)
    local lower = text:lower():gsub("windows[-_]gnullvm", "")
    local compiler = "g" .. "cc"
    for _, pattern in ipairs({"windows[-_]gnu", "windows[-_]msvc", "min" .. "gw", "dll" .. "tool",
            "%f[%w_]" .. compiler .. "%f[^%w_]", "lib" .. compiler, "lib" .. "stdc%+%+", "lib" .. "winpthread"}) do
        if lower:find(pattern) then return true end
    end
    return false
end

local function unread(file)
    return file:match("^engine/") or file:match("^LICENSES/") or file:match("^markdowns/plan/results/.*%.md$")
        or file == "Cargo.lock" or file == "website/package-lock.json" or file == "THIRD-PARTY-NOTICES.md"
        or file == "tools/windows/gnu-names.psd1" or file == "tools/tests/target.ps1"
end

local function exceptions(root)
    local allowed = {}
    local function keep(file, line)
        if os.isfile(path.join(root, file)) then allowed[file .. ": " .. line] = 0 end
    end
    local zig = "tools/windows/zig.rs"
    keep(zig, 'if arg == "--target=' .. legacy .. '" {')
    keep(zig, 'zig.arg("--target=' .. legacy:gsub("%-pc", "") .. '");')
    local hash_value = "54a03aa8b821b0d0bc4bc826e7e66771483ebaf896fd26d826d67a3bcdfd6006"
    local pins = "tools/pipeline/backends/windows/rust.json"
    keep(pins, '"' .. component .. '": "' .. hash_value .. '",')
    local binding = "tools/pipeline/backends/windows/build.lua"
    keep(binding, 'local definitions = path.join(e.paths.zig, "lib/libc/' .. component:sub(6) .. '")')
    keep(binding, 'invoke(e, zig, {"cc","--target=' .. legacy:gsub("%-pc", "") .. '","-E","-P","-w","-x","c",')
    keep(binding, 'invoke(e, zig, {"dll' .. 'tool","-m","i386:x86-64","-d",source,"-l",lib})')
    keep("tools/tests/expected.json", '"' .. component .. '",')
    if os.isfile(path.join(root, pins)) then
        local rust = json.loadfile(path.join(root, pins))
        local packages = json.loadfile(path.join(root, "tools/pipeline/backends/windows/packages.json"))
        local items = {}
        for name, value in pairs(rust.Components) do table.insert(items, name .. "=" .. value) end
        table.sort(items)
        local pin = table.concat({rust.Version .. "-" .. rust.Target, table.concat(items, " "),
                                  table.concat(rust.ImportLibraries, " "), packages.zig.Hash}, " ")
        keep("tools/pipeline/backends/windows/backlog-tools.json", '"pin": "' .. pin .. '"')
    end
    -- Rollback sources are still scanned as text while present.
    local tool = "tools/windows/toolchain.ps1"
    keep(tool, 'Invoke-Compiler "$($paths.zig)/zig.exe" cc --target=' .. legacy:gsub("%-pc", "") ..
               " '-E' '-P' -w -x c " .. string.char(96))
    keep(tool, 'Invoke-Compiler "$($paths.zig)/zig.exe" dll' .. 'tool -m i386:x86-64 -d $source -l $library')
    keep(tool, '$definitions = "$($paths.zig)/lib/libc/' .. component:sub(6) .. '"')
    keep(tool, 'if (Test-Path -LiteralPath $library) { throw "' .. component .. ' already carries lib$Name.a. Remove $Name from rust.psd1." }')
    keep("tools/windows/rust.psd1", "'" .. component .. "' = '" .. hash_value .. "'")
    keep("tools/windows/rust.psd1", "# Windows libraries that locked crates link by name and " .. component .. " does not carry.")
    keep("tools/tests/expected.psd1", "'tools/windows/rust.psd1' = 'cargo', 'rustc', 'rustfmt', 'rust-std', '" .. component .. "', 'wasm-std'")
    keep("tools/windows/setup.ps1", "'" .. component .. [[' = "$libraries/self-contained/libunwind.a"]])
    keep("tools/windows/target.ps1", "$name = $item.Name -replace '^" .. component .. "-'")
    return allowed
end

local function scan(file, text, allowed, results)
    if unread(file) then return end
    local number = 0
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        if rejected(line) then
            local key = file .. ": " .. line:match("^%s*(.-)%s*$")
            if allowed[key] then allowed[key] = allowed[key] + 1
            else table.insert(results, file .. ":" .. number) end
        end
    end
end

local function sources(ctx)
    local environment = import("tools.pipeline.domains.build.environment", {rootdir = ctx.root, anonymous = true})
    local profile = environment.resolve({root = ctx.root, command = "doctor", offline = true, inputs = {},
        host = ctx.host, target = ctx.target, host_arch = ctx.host_arch, target_arch = ctx.target_arch})
    local listing = profile.invoke(profile, profile.git, {"ls-files", "-z", "--cached", "--others", "--exclude-standard"})
    local files = {}
    for file in listing:gmatch("[^%z]+") do
        if os.isfile(path.join(ctx.root, file)) then table.insert(files, file) end
    end
    assert(#files > 0, "missing repository inventory")
    return files
end

local function equal(actual, expected)
    table.sort(actual); table.sort(expected)
    assert(#actual == #expected and table.concat(actual, "\n") == table.concat(expected, "\n"),
           "expected [" .. table.concat(expected, ", ") .. "], observed [" .. table.concat(actual, ", ") .. "]")
end

local function linker(config)
    local active, flags = false, {}
    for line in config:gmatch("[^\r\n]+") do
        local section = line:match("^%s*%[([^%]]+)%]%s*$")
        if section then active = section == "target." .. triplet end
        local row = active and line:match("^%s*rustflags%s*=%s*(%[.*%])%s*$")
        if row then flags = json.decode(row) end
    end
    local missing = {}
    for _, required in ipairs({"--stack=8388608", "-Xlink=-lldignoreenv"}) do
        local found = false
        for i = 2, #flags do
            if flags[i - 1] == "-C" and flags[i] == "link-arg=" .. required then found = true end
        end
        if not found then table.insert(missing, required) end
    end
    return missing
end

local function graph(lines)
    local names, findings = {}, {}
    for line in lines:gmatch("[^\r\n]+") do names[line:match("^(%S+)") or ""] = true end
    if not names.windows_x86_64_gnullvm then table.insert(findings, "missing windows_x86_64_gnullvm") end
    for _, name in ipairs({"windows_x86_64_gnu", "winapi-" .. legacy, "windows_x86_64_msvc"}) do
        if names[name] then table.insert(findings, name) end
    end
    return findings
end

local function install(folders, settings)
    local found = {}
    for _, name in ipairs(folders) do
        local leaf = path.filename(name)
        if leaf:sub(1, #component + 1) == component .. "-" then leaf = leaf:sub(#component + 2) end
        if rejected(leaf) then table.insert(found, name) end
    end
    for key in pairs(settings) do if rejected(key) then table.insert(found, key) end end
    return found
end

function check(ctx, row, spec, dir)
    local id = row.id
    if id == "source-names" then
        local allowed, found = exceptions(ctx.root), {}
        for _, file in ipairs(sources(ctx)) do
            if not unread(file) then scan(file, io.readfile(path.join(ctx.root, file)), allowed, found) end
        end
        for key, n in pairs(allowed) do if n ~= 1 then table.insert(found, key .. " occurred " .. n .. " times") end end
        equal(found, spec.expected)
    elseif id == "rust-start-planted" or id == "rust-starts-listed" then
        local starts = import("tools.pipeline.domains.build.target_starts", {rootdir = ctx.root, anonymous = true})
        starts.check(ctx, spec, spec.extension and sources(ctx) or {})
    elseif id:match("^linker%-") then
        local config = io.readfile(path.join(ctx.root, spec.file))
        if spec.remove then
            local removal = ', "-C", "link-arg=' .. spec.remove .. '"'
            local start, stop = config:find(removal, 1, true)
            assert(start, "missing linker control")
            config = config:sub(1, start - 1) .. config:sub(stop + 1)
        elseif spec.replace then config = config:gsub("%-%-stack=8388608", spec.replace)
        elseif spec.comment then config = config:gsub("rustflags =", "# rustflags =") end
        equal(linker(config), spec.expected)
    elseif id == "unused-exception" then
        local key = 'if arg == "--target=' .. legacy .. '" {'
        local allowed, found = {[spec.file .. ": " .. key] = 0}, {}
        local text = io.readfile(path.join(ctx.root, spec.file))
        assert(text:find(key, 1, true), "missing original target exception")
        local changed = text:gsub(legacy:gsub("%-", "%%-") .. '" {', triplet .. '" {')
        scan(spec.file, changed, allowed, found)
        assert(allowed[spec.file .. ": " .. key] == 0, spec.expected)
    elseif id == "leftover-install" then
        local items = {"tools/rust/1.0.0-" .. legacy, "tools/rust/1.0.0-" .. triplet, "tools/bin/dll" .. "tool.exe",
                       "cache/downloads/" .. spec.archives[1] .. "-" .. legacy .. ".tar.xz",
                       "cache/downloads/" .. component .. "-1.0.0-" .. triplet .. ".tar.xz"}
        local settings = {[spec.setting] = true, [spec.setting:sub(1, -5)] = true}
        equal(install(items, settings), {items[1], items[3], items[4], spec.setting:sub(1, -5)})
    elseif id == "gnu-graph" then
        equal(graph(table.concat(spec.graph, "\n")), spec.expected)
    elseif spec.violations then
        local found, text = {}, legacy
        if spec.section then
            local config = io.readfile(path.join(ctx.root, spec.file))
            text = config:gsub("windows%-gnullvm", "windows-" .. "gnu")
        elseif spec.field then text = json.encode({[spec.field] = legacy})
        elseif spec.setting then text = spec.setting:sub(1, -5) .. ' = "tool"'
        elseif spec.files and #spec.files == 1 then text = "| Target | " .. legacy .. " |" end
        for _, file in ipairs(spec.files or {spec.file}) do scan(file, text, {}, found) end
        assert(#found == spec.violations, "wrong number of source name findings")
    else
        local build = import("tools.pipeline.core.build", {rootdir = ctx.root, anonymous = true})
        local env = build.env(ctx)
        if id == "installed-names" then
            local names = {}
            for _, folder in ipairs(spec.folders) do
                local root = path.join(env.data, folder)
                assert(os.isdir(root), root)
                for _, file in ipairs(os.filedirs(path.join(root, "*"), {hidden = true})) do table.insert(names, file) end
            end
            equal(install(names, env.envs), spec.expected)
        elseif id == "compiler-host" then
            local installation = import("tools.pipeline.domains.build.installation", {rootdir = ctx.root, anonymous = true})
            installation.verify(env, false, {rust = true})
            local info = env.invoke(env, env.rustc, spec.arguments)
            local hosts = {}
            for line in info:gmatch("[^\r\n]+") do
                if line:sub(1, #spec.field + 2) == spec.field .. ": " then table.insert(hosts, line:sub(#spec.field + 3)) end
            end
            equal(hosts, {env.target_triple})
        elseif id == "graph" or id == "graph-steam" then
            local args = {"tree", "--locked", "--offline", "--workspace", "--target", env.target_triple,
                          "--edges", "normal,build,dev", "--prefix", "none"}
            if #spec.features > 0 then table.insert(args, "--features"); table.insert(args, table.concat(spec.features, ",")) end
            local output = build.cargo(ctx, args, {curdir = ctx.root})
            equal(graph(output), spec.expected)
        else raise("unknown target check %s", id) end
    end
    return true
end
