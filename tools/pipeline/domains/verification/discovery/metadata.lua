local f = import("fixture", {rootdir = os.scriptdir(), anonymous = true})
local base = path.join(os.scriptdir(), "../../..")
local data = import("core.data", {rootdir = base, anonymous = true})
local build = import("core.build", {rootdir = base, anonymous = true})
local cargo = import("domains.build.cargo", {rootdir = base, anonymous = true})

function workspace(ctx, work)
    local policy = import("domains.build.slot_metadata", {rootdir = base, anonymous = true})
    local src = policy.case_source(work, path.filename(work))
    local dir = f.checkout(ctx, path.directory(src), {"Cargo.toml", "Cargo.lock", "game", "tools/addons/dotnet/pack"})
    local stub = path.join(dir, "engine/wasmtime/crates/wasmtime")
    f.write(path.join(stub, "Cargo.toml"), '[package]\nname = "wasmtime"\nversion = "0.0.0"\n[workspace]\n')
    f.write(path.join(stub, "src/lib.rs"), "")
    return dir
end

function extra(dir, folder, name)
    f.write(path.join(dir, folder, "Cargo.toml"), '[package]\nname = "' .. name .. '"\nversion = "0.0.0"\n')
    f.write(path.join(dir, folder, "src/lib.rs"), "")
end

-- Cargo owns membership, including implicit path dependencies and single-quoted members.
function members(ctx, dir, inventory)
    -- Metadata needs a recorded compiler, never a link step or a download.
    -- Use the read-only toolchain context and Cargo's full installation check.
    local request = f.request(ctx)
    local ancestor = dir
    while ancestor ~= ctx.root do
        for _, name in ipairs({"config", "config.toml"}) do
            local config = path.join(ancestor, ".cargo", name)
            assert(not os.exists(config) and not os.islink(config), "unexpected Cargo configuration " .. config)
        end
        local parent = path.directory(ancestor)
        assert(parent and #parent < #ancestor, "metadata fixture outside this checkout")
        ancestor = parent
    end
    local config = path.join(ctx.root, ".cargo/config.toml")
    assert(not os.islink(config) and not os.islink(path.directory(config)), "linked Cargo configuration")
    -- The slot driver binds the current case before Build creates a Cargo
    -- directory. The checkout is read-only and copies own their scratch paths.
    local env, target = build.metadata_env(request, dir)
    if ctx.slot then
        local outputs = dir == ctx.root and path.join(ctx.work_dir, "checkout-inventory") or dir
        assert(env.data == ctx.data_root and env.slot == ctx.slot and env.command == "layout" and
               env.cargo_home == path.join(outputs, ".data/cargo") and env.envs.CARGO_HOME == env.cargo_home and
               target == path.join(outputs, ".data/target"), "Metadata output escaped the active case")
    end
    local tracked = env.invoke(env, env.git, {"rev-parse", "--verify", "HEAD:.cargo/config.toml"})
    local current = env.invoke(env, env.git, {"hash-object", "--", ".cargo/config.toml"})
    assert(current:trim() ~= "" and tracked == current, "changed workspace Cargo configuration")
    local result = cargo.invoke(request, env, {"metadata", "--no-deps", "--offline", "--format-version", "1",
        "--manifest-path", path.join(dir, "Cargo.toml")}, {envs={CARGO_TARGET_DIR=target}})
    local actual = data.decode(result, "offline cargo metadata")
    local expected, seen, errors = {}, {}, {}
    for _, item in ipairs(inventory.Members) do
        if item.State == "current" then expected[item.Path] = item.Name end
    end
    for _, item in ipairs(actual.packages) do
        local rel = path.relative(path.directory(item.manifest_path), dir):gsub("\\", "/")
        assert(not seen[rel], "repeated Cargo member " .. rel)
        seen[rel] = true
        if not expected[rel] then table.insert(errors, "inventory: unexpected member " .. rel)
        elseif expected[rel] ~= item.name then table.insert(errors, "inventory: mismatch " .. rel .. "/Cargo.toml: name") end
    end
    for rel in pairs(expected) do
        if not seen[rel] then table.insert(errors, "inventory: missing member " .. rel) end
    end
    local excludes = assert(io.readfile(path.join(dir, "Cargo.toml")):match("\nexclude%s*=%s*%[(.-)%]"), "missing workspace excludes")
    local names = {}
    for value in excludes:gmatch('"([^"]+)"') do table.insert(names, value) end
    if #f.compare(inventory.Excluded, names) ~= 0 then table.insert(errors, "inventory: mismatch Cargo.toml: exclude") end
    return errors
end

function pins(dir, inventory)
    local errors = {}
    for _, name in ipairs({"packages", "rust"}) do
        local file = "tools/pipeline/backends/windows/" .. name .. ".json"
        local values = data.read(path.join(dir, file))
        if name == "rust" then values = values.Components end
        local names = assert(inventory.Pins[file], "missing pin inventory for " .. file)
        local listed = {}
        for _, key in ipairs(names) do
            listed[key] = true
            if not values[key] then table.insert(errors, "inventory: missing pin " .. key .. " in " .. file) end
        end
        for key in pairs(values) do
            if not listed[key] then table.insert(errors, "inventory: unexpected pin " .. key .. " in " .. file) end
        end
    end
    return errors
end

function commands(dir, inventory)
    local source = io.readfile(path.join(dir, "xmake.lua"))
    local menu = assert(source:match('{nil,%s*"command",%s*"v",%s*"list",%s*"([^"]+)"}'), "missing ws menu")
    local names = {}
    for id in menu:gmatch("[^, ]+") do table.insert(names, id) end
    local errors = {}
    if #f.compare(inventory.Commands.Xmake, names) > 0 then table.insert(errors, "inventory: mismatch xmake.lua: commands") end
    local launcher = io.readfile(path.join(dir, "tools/pipeline/core/commands.lua"))
    local options = assert(launcher:match("local build%s*=%s*(%b{})"), "missing portable build command selector")
    local declared, expected = {}, {}
    for id in options:gmatch('%["([a-z0-9%-]+)"%]%s*=%s*{') do table.insert(declared, id) end
    for id in options:gmatch("([a-z0-9]+)%s*=%s*{") do table.insert(declared, id) end
    local other = {layout=true, ["test-validation-lifecycle"]=true, ["run-history"]=true,
                   ["play-client"]=true, ["play-server"]=true, run=true, catalog=true,
                   ["test-list"]=true, ["test-suite"]=true, ["test-case"]=true, ["test-batch"]=true, schedule=true}
    for _, id in ipairs(inventory.Commands.Xmake) do
        if not other[id] and not id:match("^live%-") and not id:match("^test%-live%-") then table.insert(expected, id) end
    end
    if #f.compare(expected, declared) > 0 then
        table.insert(errors, "inventory: mismatch tools/pipeline/core/commands.lua: commands")
    end
    return errors
end
