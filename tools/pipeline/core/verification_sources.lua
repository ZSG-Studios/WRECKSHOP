-- Pin the actual inputs to dispatch. The selected domain still validates
-- external artifacts, witness identity, native compiler outputs and logs.
local data = import("data", {rootdir = os.scriptdir(), anonymous = true})

local function add(files, file)
    local full = path.normalize(file)
    if os.islink(full) or not os.isfile(full) then raise("Missing or linked source %s", full) end
    files[full] = true
end

local function include(files, dir, pattern)
    if not os.isdir(dir) then return end
    if os.islink(dir) then raise("Linked input directory %s", dir) end
    for _, file in ipairs(os.files(path.join(dir, pattern))) do add(files, file) end
end

local function native(files, root, source)
    if type(source) ~= "string" or source:sub(1,1) == "/" or source:find("[\\:%$%*%?]")
        or source:find("//", 1, true) then raise("Expected a relative native source") end
    local full = root
    for part in source:gmatch("[^/]+") do
        if part == "." or part == ".." then raise("Invalid native source segment") end
        full = path.join(full, part)
        if os.islink(full) then raise("Linked native source %s", source) end
    end
    add(files, full)
end

local game_harness = {
    ["native-rust-client"]=true, ["native-rust-client-inline"]=true, ["native-rust-server"]=true,
    ["native-rust-trial-client"]=true, ["native-rust-trial-server"]=true, ["launch-trial-rust"]=true
}

local function private_sources(files, root)
    for _, source in ipairs({"Cargo.toml", "Cargo.lock", "src/main.rs", "src/macos.rs"}) do
        native(files, root, "tools/pipeline/domains/daybreak/native/" .. source)
    end
    native(files, root, "tools/pipeline/domains/build/private_files.lua")
    include(files, path.join(root,"tools/pipeline/domains/daybreak/native/src"), "**.rs")
    include(files, path.join(root,".cargo"), "**.toml")
    for _, source in ipairs({"private_process.rs", "private_windows.rs", "private_unix.rs"}) do
        native(files, root, "game/shared/networking/connection/" .. source)
    end
end

local discovery_native_suites = {
    ["receipt-refused-world"] = "native-world",
    ["receipt-refused-abi"] = "native-abi",
    ["check-missing-target"] = "native-guests"
}

local function collect(options, plan, files)
    local root, dir = options.root, plan.suite_dir
    local manifest = path.join(dir, "suite.json")
    add(files, manifest)
    if plan.manifest_digest and hash.sha256(manifest) ~= plan.manifest_digest then
        raise("Registration changed before dispatch for %s", plan.name)
    end
    add(files, path.join(dir, "run.lua"))
    for _, row in ipairs(plan.cases) do
        local file = path.join(dir, row.file)
        add(files, file)
        if row.native_source then native(files, root, row.native_source) end
        if row.file:match("%.json$") then
            local declaration = data.read(file)
            if not data.is_object(declaration) then raise("Expected one case object in %s", file) end
            if plan.name == "launch-fixtures" then
                -- Keep nested producer inputs frozen across the whole outer batch.
                local registry = import("tools.pipeline.core.registry", {rootdir=root, anonymous=true})
                assert(data.is_array(declaration.siblings) and #declaration.siblings > 0, "Missing fixture producers")
                for _, child in ipairs(declaration.siblings) do
                    assert(registry.slug(child.name) and child.name ~= plan.name, "Invalid nested fixture producer")
                    local suite = registry.read(path.join(root, "tools/tests/suites", child.name))
                    collect(options, suite, files)
                end
            end
            if declaration.id ~= nil and declaration.id ~= row.id then
                raise("Mismatched case identity for %s/%s [%s]", plan.name, row.id, file)
            end
            if declaration.native_source then native(files, root, declaration.native_source) end
            if type(declaration.declaration) == "string" and declaration.declaration:match("%.rs$") then
                native(files, root, declaration.declaration)
            end
            if type(declaration.source) == "string" and
               (declaration.source:match("%.rs$") or declaration.source:match("%.py$") or
                    declaration.source:match("%.toml$") or declaration.source:match("^tools/pipeline/.+%.lua$")) then
                native(files, root, declaration.source)
            end
        end
    end
    if options.input_file then add(files, options.input_file) end
    local pipeline = path.join(root, "tools", "pipeline")
    local domain = plan.name:match("^([a-z]+)%-") or "verification"
    if domain == "workflow" then domain = "scheduling" end
    if domain == "native" then domain = "backlog" end
    add(files, path.join(root, "xmake.lua"))
    add(files, path.join(root, "tools", "tests", "expected.json"))
    add(files, path.join(root, "tools", "tests", "register.json"))
    add(files, path.join(root, "tools", "tests", "server-groups.json"))
    include(files, path.join(pipeline, "core"), "*.lua")
    include(files, path.join(pipeline, "backends", options.host), "*.lua")
    include(files, path.join(pipeline, "backends", options.target), "*.lua")
    for _, ext in ipairs({"*.json", "*.rs"}) do
        include(files, path.join(pipeline, "backends", options.host), ext)
        include(files, path.join(pipeline, "backends", options.target), ext)
    end
    include(files, dir, "*.lua")
    include(files, dir, "*.json")
    for _, glob in ipairs({"**.lua", "**.json", "**.rs", "**.toml", "**.lock"}) do
        include(files, path.join(pipeline, "domains", domain), glob)
    end
    if domain == "verification" or domain == "backlog" or domain == "launch" or
       domain == "rendering" or domain == "gameplay" then
        local build = path.join(pipeline, "domains", "build")
        include(files, build, "*.lua")
        add(files, path.join(build, "catalog.json"))
    end
    if plan.name == "rendering-display" then
        for _, file in ipairs({"plan/materialize.lua", "plan/stock.json", "plan/display.json", "plan/pins.json",
                               "plan/receipt.json", "plan/annotation.json", "compare/checkpoints.json"}) do
            native(files, root, "tools/pipeline/domains/gameplay/" .. file)
        end
    end
    if game_harness[plan.name] or plan.name == "layout" then private_sources(files, root) end
    if plan.name == "discovery" or plan.name == "layout" then
        for _, name in ipairs({"Cargo.toml", "Cargo.lock", "markdowns/plan/delivery.md",
            "tools/pipeline/backends/windows/rust.json", "tools/pipeline/backends/windows/packages.json",
            "tools/pipeline/domains/backlog/refusal.lua", "tools/pipeline/domains/launch/workspace.lua"}) do
            add(files, path.join(root, name))
        end
    end
    if plan.name == "discovery" then
        -- Pin the readers, refusal providers and worker process lease in
        -- the parent as well as in the case-owned checkout where applicable.
        for _, lane in ipairs({"backlog", "launch"}) do
            include(files, path.join(pipeline, "domains", lane), "*.lua")
        end
        include(files, path.join(root, "tools/tests/suites/native-abi/cases"), "*.lua")
        local registry = import("registry", {rootdir=os.scriptdir(), anonymous=true})
        for _, row in ipairs(plan.cases) do
            local child = discovery_native_suites[row.id]
            if child then
                -- Freeze the same inputs the copied native selection will capture.
                collect(options, registry.read(path.join(root, "tools/tests/suites", child)), files)
            end
        end
        for _, name in ipairs({"src/main.rs", "tests/cli.rs"}) do
            add(files, path.join(root, "game/runtime/addon-worker", name))
        end
        local pack = path.join(root, "tools/addons/dotnet/pack")
        add(files, path.join(pack, "Cargo.toml"))
        include(files, path.join(pack, "src"), "**.rs")
    elseif plan.name == "layout" then
        local rust = import("domains.verification.layout_rust", {rootdir=pipeline, anonymous=true})
        for _, spec in ipairs(rust.sources()) do
            native(files, root, spec.file)
            local parent = assert(spec.file:match("^(.*)/[^/]+$"))
            local source = io.readfile(path.join(root, spec.file))
            for line in (source .. "\n"):gmatch("([^\r\n]+)") do
                local leaf = line:match('^[ \t]*include!%("(cases/[%w_/%-]+%.rs)"%);[ \t]*$')
                if leaf then native(files, root, parent .. "/" .. leaf) end
            end
        end
        native(files, root, "game/client/play/mod.rs")
        for _, name in ipairs({"daybreak","launch","gameplay/plan","gameplay/trial",
            "gameplay/contact","gameplay/session","rendering","backlog"}) do
            local dir = path.join(pipeline, "domains", name)
            include(files, dir, "*.lua")
            include(files, dir, "*.json")
        end
        for _, source in ipairs({"game/Cargo.toml", "game/server/mod.rs", "game/server/sessions/mod.rs",
            "game/runtime/mod.rs", "game/runtime/launch/mod.rs", "engine/wasmtime/crates/wasmtime/Cargo.toml",
            "tools/pipeline/domains/gameplay/live.lua", "tools/pipeline/domains/gameplay/compare/checkpoints.json",
            "tools/pipeline/domains/rendering/native/src/frames.rs", "tools/tests/suites/launch-trial-closure/suite.json"}) do
            native(files, root, source)
        end
        include(files, path.join(root, "tools/tests/suites"), "*/suite.json")
        for _, name in ipairs({"graph-row-order", "performance-and-h11-rows"}) do
            native(files, root, "tools/tests/suites/launch-fixtures/cases/" .. name .. ".json")
        end
        local build = path.join(pipeline, "domains/build")
        add(files, path.join(build, "provenance.json"))
        for _, host in ipairs({"windows","linux","macos"}) do
            for _, name in ipairs({"build.lua","launch.lua","platform.lua","verification.lua"}) do
                add(files, path.join(pipeline, "backends", host, name))
            end
        end
        for _, name in ipairs({"notices.rs","driver.rs","slots.rs","unix_driver.rs"}) do
            add(files, path.join(build, "lifecycle-native/src", name))
        end
    end
    if plan.name == "build-consumers" then
        local inventory = data.read(path.join(dir, "consumers.json"))
        for _, row in ipairs(inventory.Consumers) do
            local id = type(row.Id) == "string" and tonumber(row.Id:match("^D(%d+)$"))
            if id and id >= 338 then native(files, root, row.Path) end
        end
    end
    if plan.name == "launch-preflight" then
        native(files, root, "tools/workflow/process-preflight.lua")
    end
    if plan.name == "launch-startup" then
        for _, name in ipairs({"Cargo.toml", "Cargo.lock", "experiences/blank/tests/validation.toml",
            "experiences/blank/tests/expected/startup.txt", "game/runtime/startup.rs"}) do
            add(files, path.join(root, name))
        end
    end
end

function capture(options, plan)
    local files = {}
    collect(options, plan, files)
    local names, result = {}, data.array()
    for name in pairs(files) do table.insert(names, name) end
    table.sort(names)
    for _, file in ipairs(names) do
        local supplied = options.input_file and file == path.normalize(options.input_file)
        local digest = hash.sha256(file)
        if supplied and digest ~= options.input_digest then raise("Changed test inputs before verification") end
        local label = supplied and "<input-file>" or path.relative(file, options.root):gsub("\\", "/")
        table.insert(result, {path = label, sha256 = digest:upper()})
    end
    return result
end

function check(options, plan, frozen, phase)
    local actual = capture(options, plan)
    if #actual ~= #frozen then raise("Registered inputs changed %s for %s", phase, plan.name) end
    for i, entry in ipairs(actual) do
        if entry.path ~= frozen[i].path or entry.sha256 ~= frozen[i].sha256 then
            raise("Registered inputs changed %s for %s [%s]", phase, plan.name, entry.path)
        end
    end
end
