-- Only the selected full fixture suite can enter this path. Nested suites
-- use the outer step and never acquire a second slot or a primary workspace.
local here = os.scriptdir()
local registry = import("registry", {rootdir=here, anonymous=true})
local data = import("data", {rootdir=here, anonymous=true})

local nested_group_count = 8
local direct = {"barrier-evidence", "contact-review", "selected-row-envelope", "contact-host-revalidation", "selected-original-acceptance",
                "contact-join", "selected-row-source-change", "selected-row-producer-boundary"}

function producer_inventory(spec, id)
    assert(data.is_object(spec) and spec.id == id, "Wrong fixture descriptor")
    for _, direct_id in ipairs(direct) do
        if id == direct_id then
            assert(spec.siblings == nil, "Direct fixture cannot declare producers")
            return nil
        end
    end
    assert(data.is_array(spec.siblings) and #spec.siblings > 0, "Missing fixture producer inventory")
    return spec.siblings
end

local function manifest(root, name)
    return registry.read(path.join(root, "tools/tests/suites", name))
end

function registration(root)
    local suite = manifest(root, "launch-fixtures")
    local counts = data.read(path.join(root, "tools/tests/expected.json")).RegisteredCounts
    local expected = nested_group_count + #direct
    assert(#suite.cases == expected and counts[suite.name] == expected,
           "Incomplete isolated launch fixtures")
    for i, id in ipairs(direct) do
        local row = suite.cases[nested_group_count + i]
        assert(row.id == id and row.file == "cases/" .. id .. ".json",
               "Wrong direct isolated launch fixture at " .. (nested_group_count + i))
    end
    local fixtures = import("tools.pipeline.domains.launch.fixtures", {rootdir=root, anonymous=true})
    assert(type(fixtures.isolated_producer_root) == "function", "Missing isolated producer binding")
    return suite
end

local function exact(ctx, suite)
    assert(ctx.name == suite.name and ctx.scope == "suite" and ctx.suite_dir == suite.suite_dir
           and ctx.coordinator == suite.coordinator and #ctx.cases == #suite.cases,
           "Wrong fixture selection")
    for i, row in ipairs(suite.cases) do
        assert(ctx.cases[i].id == row.id and ctx.cases[i].file == row.file,
               "Wrong fixture case at " .. i)
    end
end

local function native_fixture(name)
    return name == "gameplay-rejoin" or name == "rendering-display" or
           name == "rendering-performance" or name == "rendering-physics"
end

local function cargo(child, active, target, e, argv, options)
    active()
    assert(e.root == child.root and e.data == child.data_root and e.slot == child.slot
           and e.envs.WRECKSHOP_VALIDATION_SLOT == child.slot and e.envs.WRECKSHOP_VALIDATION_DATA == child.data_root
           and e.slot_driver == child.slot_driver and e.envs.WRECKSHOP_VALIDATION_JOB == child.job
           and e.envs.WRECKSHOP_VALIDATION_STEP == os.getenv("WRECKSHOP_VALIDATION_STEP")
           and e.cargo_home == path.join(e.data,"cache/cargo") and e.envs.CARGO_HOME == e.cargo_home
           and e.envs.CARGO_NET_OFFLINE == "true" and options.curdir == e.root and not options.envs,
           "Wrong fixture Cargo environment")
    assert(target and native_fixture(child.name), "Fixture has no native build")
    local domain = path.join(e.root, "tools/pipeline/domains")
    local expected
    if child.name == "gameplay-rejoin" then
        expected = {"build","--offline","--locked","--manifest-path",
                    path.join(domain,"gameplay/session/native/Cargo.toml"),"--target",e.target_triple,
                    "--target-dir",target,"--bin","ws-gameplay-evidence",
                    "--message-format=json","--color","never"}
    else
        assert(child.name == "rendering-display" or child.name == "rendering-performance"
               or child.name == "rendering-physics", "Fixture has no native build")
        expected = {"build","--offline","--locked","--manifest-path",
                    path.join(domain,"rendering/native/Cargo.toml"),"--target-dir",
                    target,"--target",e.target_triple,
                    "--message-format=json","--bin","wreckshop-rendering"}
    end
    assert(#argv == #expected, "Wrong fixture Cargo argument count")
    for i, arg in ipairs(expected) do assert(argv[i] == arg, "Wrong fixture Cargo argument " .. i) end
    return expected[5], active
end

function bind(ctx, invoke)
    local driver = ctx.slot_driver
    local lease = assert(driver.fixture_lease, "Missing selected fixture lease")
    local step = lease(ctx)
    assert(type(step) == "string" and #step == 64 and step:match("^[A-F0-9]+$")
           and type(ctx.run_id) == "string" and #ctx.run_id == 32 and ctx.run_id:match("^[0-9a-f]+$")
           and ctx.work_dir == path.join(ctx.data_root,"testing/multiplayer/launch-fixtures",ctx.run_id,ctx.name),
           "Wrong fixture step or run root")
    local suite = registration(ctx.root)
    local fixtures = import("tools.pipeline.domains.launch.fixtures", {rootdir=ctx.root, anonymous=true})
    exact(ctx, suite)
    local row_index, group, ordinal, running = 1
    local function current()
        assert(driver.task == "ws-slot" and driver.isolated == true and driver.fixture_lease == lease and lease(ctx) == step
               and step == os.getenv("WRECKSHOP_VALIDATION_STEP") and ctx.can_execute == true
               and ctx.command == "test-live-fixtures" and ctx.offline == true and not ctx.subject
               and ctx.host == "windows" and ctx.target == ctx.host and ctx.host_arch == "x86_64"
               and ctx.target_arch == ctx.host_arch and not ctx.diagnostic, "Inactive fixture selection")
    end
    current()
    function driver.fixture_case(parent, row, file, dir, check)
        current()
        local expected = suite.cases[row_index]
        assert(parent == ctx and not group and expected and row.id == expected.id and row.file == expected.file
               and file == path.join(suite.suite_dir, expected.file) and dir == path.join(ctx.work_dir, row.id),
               "Wrong active fixture group")
        local spec = data.read(file)
        local siblings = producer_inventory(spec, row.id)
        group, ordinal = spec, 1
        current()
        local result = table.pack(check(row, file, dir))
        current()
        local count = siblings and #siblings or 0
        assert(not running and ordinal == count + 1 and result.n == 1 and result[1] == true,
               "Incomplete fixture group")
        group, row_index = nil, row_index + 1
        return true
    end
    function driver.invoke_fixture(parent, child)
        current()
        local declared = group and group.siblings and group.siblings[ordinal]
        assert(parent == ctx and not running and declared and declared.name == child.name
               and registry.slug(child.name) and child.name ~= ctx.name and child.slot_driver
               and child.slot_driver.invoke_fixture == driver.invoke_fixture
               and child.slot_driver.fixture_lease == lease and not child.on_case and not child.subject
               and child.slot_driver.task == driver.task and child.slot_driver.isolated == true
               and data.is_object(child.inputs) and table.empty(child.inputs)
               and child.work_dir == path.join(ctx.work_dir, group.id, tostring(ordinal)),
               "Unexpected nested fixture request")
        local registered = manifest(ctx.root, child.name)
        exact(child, registered)
        assert(#declared.rows == #registered.cases, "Incomplete fixture producer")
        for i, row in ipairs(registered.cases) do
            assert(declared.rows[i].id == row.id, "Wrong fixture producer row")
        end
        local function active()
            current()
            assert(running == child and child.slot_driver == driver and child.name == registered.name
                   and child.work_dir == path.join(ctx.work_dir, group.id, tostring(ordinal))
                   and fixtures.isolated_producer_root(child) == child.work_dir, "Inactive fixture producer")
            for _, key in ipairs({"root","slot","job","phase","data_root","run_id","command","cancelled",
                                  "host","host_arch","target","target_arch","offline","can_execute","diagnostic"}) do
                assert(child[key] == ctx[key], "Changed fixture binding " .. key)
            end
        end
        -- registry.copy clones the driver table. Retain the original selected lease.
        child.slot_driver, running = driver, child
        active()
        local file = path.join(child.work_dir,"sources.json")
        assert(os.isfile(file) and not os.islink(file), "Missing isolated fixture pin record")
        local digest = hash.sha256(file)
        local pins = data.read(file)
        assert(data.is_array(pins) and #pins > 0, "Invalid isolated fixture pins")
        local target
        if native_fixture(child.name) then
            -- Slot registration binds the job. The run and two registration
            -- ordinals identify one native target within its preview-owned build tree.
            local build = path.join(ctx.data_root, "build")
            local fixture_targets = path.join(build, "f")
            target = path.join(fixture_targets, ctx.run_id .. "-" .. row_index .. "-" .. ordinal)
            assert(not os.islink(build) and not os.islink(fixture_targets) and
                   not os.exists(target) and not os.islink(target), "Existing or linked native fixture target")
            assert(child.fixture_native_target == nil, "Unexpected native fixture target binding")
            child.fixture_native_target = function()
                active()
                return target
            end
        end
        driver.fixture_cargo = function(e, args, opts) return cargo(child, active, target, e, args, opts) end
        local result = invoke(child, active, pins)
        driver.fixture_cargo, child.fixture_native_target = nil, nil
        active()
        assert(os.isfile(file) and not os.islink(file) and hash.sha256(file) == digest, "Changed fixture pin record")
        running, ordinal = nil, ordinal + 1
        return result
    end
    return function()
        current()
        assert(not running and not group and row_index == #suite.cases + 1, "Incomplete isolated fixture suite")
        driver.invoke_fixture, driver.fixture_case = nil, nil
    end
end
