-- CORE-00 uses a built client, its Cargo tree and a fresh per-run package root.
local function inventory(ctx, data)
    local expected = data.read(path.join(ctx.root, "tools/tests/expected.json"))
    local manifest = data.read(path.join(ctx.suite_dir, "suite.json"))
    local startup
    for _, suite in ipairs(expected.Suites) do
        if suite.Id == "startup" then
            assert(not startup, "duplicate startup inventory")
            startup = suite
        end
    end
    assert(startup and startup.State == "current" and startup.Check == "CORE-00" and
           startup.Runner == "startup", "missing startup inventory")
    local blank
    for _, experience in ipairs(expected.Experiences) do
        if experience.Id == "blank" then
            assert(not blank, "duplicate blank experience")
            blank = experience
        end
    end
    assert(blank and blank.State == "current" and blank.Suite == startup.Id and blank.Check == startup.Check
           and blank.Path == "experiences/blank", "missing blank startup binding")
    local groups, languages = {}, {}
    for group, count in pairs({Pass = 16, Refused = 19, Control = 5}) do
        assert(#startup[group] == count, "startup %s count differs", group)
        for _, id in ipairs(startup[group]) do
            assert(not groups[id], "duplicate expected startup case %s", id)
            groups[id] = group
        end
    end
    assert(#expected.Languages == 9 and #expected.Catalog == 10, "movement inventory differs")
    for _, lang in ipairs(expected.Languages) do
        local id = "catalog-movement-" .. lang
        assert(not languages[id] and groups[id] == "Pass", "missing or duplicate %s", id)
        languages[id] = true
    end
    local seen = {}
    for _, row in ipairs(manifest.cases) do
        assert(groups[row.id] and not seen[row.id], "unknown or duplicate startup case %s", row.id)
        assert(not row.id:find("^catalog%-movement%-") or languages[row.id], "unknown movement language")
        seen[row.id] = true
    end
    for id in pairs(groups) do assert(seen[id], "missing startup case %s", id) end
    return groups, expected.Catalog
end

local function strings(data, values, name)
    if type(values) == "string" then values = {values} end
    assert(data.is_array(values) and #values > 0, "supply %s as a nonempty string array", name)
    for _, value in ipairs(values) do assert(type(value) == "string", "invalid %s value", name) end
    return values
end

local function new_work(ctx, id)
    local work = ctx.inputs.Work and path.absolute(ctx.inputs.Work, ctx.root) or path.join(ctx.work_dir, "packages")
    if ctx.scope == "case" then work = path.join(work, id) end
    local base = ctx.data_root or path.join(ctx.root, ".data")
    local relative = path.relative(work, base):gsub("\\", "/")
    assert(not path.is_absolute(relative) and relative ~= "." and relative ~= ".." and
           not relative:find("^%.%./"), "startup Work must be isolated under .data")
    local item = base
    assert(os.isdir(item) and not os.islink(item), "missing or linked workspace data")
    for name in relative:gmatch("[^/]+") do
        item = path.join(item, name)
        assert(not os.islink(item), "linked startup work path")
    end
    assert(not os.exists(work), "startup Work already exists")
    os.mkdir(work)
    assert(os.isdir(work) and not os.islink(work), "invalid startup Work directory")
    return work
end

local function catalog_directory(root, work, spec)
    if spec.cwd == "empty" then
        local empty = path.join(work, spec.id)
        assert(not os.exists(empty) and not os.islink(empty), "catalog directory already exists")
        os.mkdir(empty)
        return empty
    end
    if spec.cwd == "outside" then
        -- Only the child's current directory leaves the checkout. Logs and inputs stay inside.
        local outside = path.absolute("..", root)
        assert(path.relative(outside, root) == "..", "catalog working directory is not outside the repository")
        local item = outside
        while true do
            assert(os.isdir(item) and not os.islink(item), "missing or linked catalog working directory")
            local parent = path.absolute("..", item)
            if parent == item then break end
            item = parent
        end
        return outside
    end
    assert(spec.cwd == nil, "unknown catalog working directory")
    return root
end

function prepare(ctx)
    assert(ctx.name == "launch-startup" and ctx.host == ctx.target and ctx.host_arch == ctx.target_arch,
           "launch-startup requires a native target")
    local modules = {rootdir = ctx.root, anonymous = true}
    local workspace = import("tools.pipeline.domains.launch.workspace", modules)
    local isolated, refuse
    if os.getenv("WRECKSHOP_VALIDATION_SLOT") and not ctx.slot then
        -- The isolated discovery child has a verification plan in a copy,
        -- never the real startup slot or its writable Build environment.
        refuse = import("tools.pipeline.domains.launch.refusal",modules).bind(ctx)
    else
        isolated = workspace.selected(ctx)
    end
    local data = import("tools.pipeline.core.data", modules)
    local groups, catalog = inventory(ctx, data)
    local supplied = ctx.inputs.Program ~= nil or ctx.inputs.Dependencies ~= nil or ctx.inputs.Work ~= nil
    local program, dependencies, client_sha256
    if supplied then
        program = strings(data, ctx.inputs.Program, "Program")
        dependencies = strings(data, ctx.inputs.Dependencies, "Dependencies")
        assert(program[1]:find("%S") and type(ctx.inputs.Work) == "string" and ctx.inputs.Work:find("%S"),
               "supply Program, Dependencies and a new Work folder")
    else
        assert(ctx.scope == "suite", "focused startup requires Program, Dependencies and Work")
    end
    local checks = import("tools.pipeline.domains.launch.startup_checks", modules)
    local packages = import("tools.pipeline.domains.launch.startup_packages", modules)
    local process = import("tools.pipeline.domains.launch.process", modules)
    local counts = import("tools.pipeline.backends." .. ctx.host .. ".launch", modules).startup()
    -- Only synthetic tree controls supply independent lifetime counts on polling hosts.
    local independent = {["guest-runtime"]="dependency-control", ["no-guest-runtime"]="dependencies",
                         ["leftover-process"]="tree-control", ["leftover-grandchild"]="tree-control"}
    for _, selected in ipairs(ctx.cases) do
        assert(counts.lifetime == true or independent[selected.id],
               "launch-startup/%s [%s] needs complete lifetime process accounting on %s",
               selected.id, selected.file, ctx.host)
    end
    local golden = io.readfile(path.join(ctx.root, "experiences/blank/tests/expected/startup.txt"),
                               {encoding = "binary"}):gsub("\r\n", "\n")
    if golden:sub(-1) ~= "\n" then golden = golden .. "\n" end
    local work, read_fixture_target
    local function check(context, row, spec, case_dir)
        local group = groups[row.id]
        assert(counts.lifetime == true or independent[row.id] == spec.kind, "unsupported lifetime observation")
        assert((group == "Refused") == (spec.refuse ~= nil), "wrong refusal expectation")
        local control = spec.kind == "dependency-control" or spec.kind == "tree-control" or
                        spec.guest_free == true or spec.drop_first ~= nil
        assert((group == "Control") == control, "wrong control expectation")
        if refuse then
            refuse(row,case_dir)
            raise("Startup refusal fixture returned unexpectedly")
        end
        if isolated then
            assert(workspace.selected(context) and case_dir == path.join(context.work_dir,row.id),
                   "Wrong isolated startup case directory")
        end
        work = work or new_work(context, row.id)
        if not program then
            local prepare = import("tools.pipeline.domains.launch.startup_prepare", modules)
            local built = prepare.client(context, process, data)
            program, dependencies, client_sha256 = built.program, built.dependencies, built.sha256
        end
        local function observe(args, cwd, fixture)
            assert(not context.cancelled(), "cancelled before startup")
            local request = {cwd = cwd, dir = path.join(case_dir, "process"), timeout_ms = 60000,
                             observe_tree = true, allow_failure = fixture ~= nil or spec.refuse ~= nil}
            if fixture then
                request.control = fixture
            else
                request.argv = {}
                for _, arg in ipairs(program) do table.insert(request.argv, arg) end
                for _, arg in ipairs(args) do table.insert(request.argv, arg) end
                if client_sha256 then
                    request.verify = function()
                        assert(os.isfile(program[1]) and not os.islink(program[1]) and
                               hash.sha256(program[1]):upper() == client_sha256,
                               "Prepared startup client changed before launch")
                    end
                end
            end
            return process.run(context, request)
        end
        local function command(args, cwd)
            checks.program(spec, observe(args, cwd or context.root), counts.normal, golden, catalog)
        end
        if spec.kind == "dependencies" or spec.kind == "dependency-control" then
            checks.dependencies(spec, dependencies)
        elseif spec.kind == "tree-control" then
            checks.tree_control(spec, observe(nil, context.root, row.id), counts)
        elseif spec.kind == "startup" then
            if context.host == "windows" and spec.link and not read_fixture_target then
                local bridge = import("tools.pipeline.domains.build.lifecycle_bridge", modules)
                local receipt, digest
                read_fixture_target, receipt, digest = bridge.prepare_fixture_target_reader(context)
                assert(type(read_fixture_target) == "function", "Missing verified Windows fixture target reader")
                print("fixture-target receipt %s %s", digest, receipt)
            end
            packages.exercise(context.root, work, spec, function (copy)
                command({"--startup", copy, spec.experience})
            end, read_fixture_target)
        elseif spec.kind == "catalog" then
            local args = {"--catalog"}
            if spec.item then table.insert(args, spec.item) end
            command(args, catalog_directory(context.root, work, spec))
        elseif spec.kind == "usage" then
            local args = {spec.flag, context.root}
            if spec.experience then table.insert(args, spec.experience) end
            command(args)
        else
            raise("unknown startup case kind %s", tostring(spec.kind))
        end
        assert(not context.cancelled(), "cancelled after startup")
        print("PASS " .. row.id)
        return true
    end
    local function finish()
        if not supplied then
            assert(client_sha256 and os.isfile(program[1]) and not os.islink(program[1])
                   and hash.sha256(program[1]):upper() == client_sha256, "prepared startup client changed")
        end
    end
    return check, finish
end
