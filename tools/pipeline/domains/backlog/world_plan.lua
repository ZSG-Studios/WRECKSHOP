-- Keep an independent 0A inventory. Focused selection must not conceal
-- a renamed, missing, duplicated or rerouted case.
local rules = {
    "w01_child_pose_follows_its_parent",
    "w02_rotated_parent_turns_forward_to_negative_x",
    "w03_cycle_changes_nothing",
    "w04_self_parent_changes_nothing",
    "w05_detach_before_any_update_keeps_the_world_pose",
    "w06_detach_keeps_position_and_rotation",
    "w07_destroying_a_parent_is_refused",
    "w08_destroyed_slot_is_reused_with_a_new_generation",
    "w09_old_handle_is_refused_by_every_operation",
    "registry::tests::w10_each_wrong_field_is_named",
    "w11_invalid_create_adds_nothing",
    "w12_snapshot_holds_only_live_objects",
    "w13_restore_uses_a_new_epoch",
    "w14_invalid_snapshot_is_refused",
    "w15_first_difference_names_the_line",
    "registry::tests::w16_last_generation_retires_its_slot",
    "world::tests::w17_shutdown_joins_threads_and_drops_the_world_once",
    "w18_detach_from_a_zero_scale_parent_is_refused",
    "w19_detach_that_overflows_is_refused",
    "w20_detach_without_a_parent_is_refused",
    "w21_invalid_move_changes_nothing",
    "w22_reparent_event_names_child_and_parent",
    "w23_detach_of_a_sheared_pose_is_refused",
    "w24_detach_from_an_unequal_scale_keeps_an_unsheared_pose",
}

local controls = {
    {id = "p1-one-worker-ascending", workers = 1, order = "ascending"},
    {id = "p2-one-worker-descending", workers = 1, order = "descending"},
    {id = "p3-four-workers-ascending", workers = 4, order = "ascending"},
    {id = "p4-four-workers-descending", workers = 4, order = "descending"},
    {id = "m1-probe-process-isolation", workers = 4, order = "descending"},
    {id = "n1-reject-completion-order", workers = 4, order = "descending", fault = "--commit-as-completed"},
    {id = "n2-reject-wrong-pose", workers = 1, order = "ascending", mutation = "world 2 4 0"},
    {id = "n4-detect-ordering-timeout", workers = 4, order = "ascending", fault = "--hang"},
    {id = "n5-receipt-controls", controls = "complete,missing,compiler,linker,artifacts,inputs"},
}

local function inventory()
    local records = {
        {id = "g1-runtime-graph", package = "wreckshop-world", source = "game/shared/world/Cargo.toml"},
        {id = "n3-forbidden-game-packages", package = "wreckshop", source = "game/Cargo.toml"}
    }
    for index, filter in ipairs(rules) do
        local module = filter:match("^(%w+)::tests::")
        local leaf = filter:match("([%w_]+)$")
        assert(leaf:sub(1, 4) == string.format("w%02d_", index), "world rule number differs")
        local folder = module and "src/cases/" .. module or "tests/cases/world"
        table.insert(records, {id = leaf:gsub("_", "-"), filter = filter,
            source = "game/shared/world/" .. folder .. "/" .. leaf .. ".rs",
            profile = module and "world-lib" or "world-integration"})
    end
    for _, spec in ipairs(controls) do
        spec.source = spec.controls and "tools/pipeline/domains/backlog/world_receipt.lua" or
                      "game/shared/world/examples/world-probe.rs"
        table.insert(records, spec)
    end
    return records
end

function select_cases(ctx, common, backend)
    assert(ctx.name == "native-world" and ctx.offline == true, "expected native-world offline context")
    assert(ctx.scope == "suite" or ctx.scope == "case", "invalid native-world scope")
    for key, value in pairs(ctx.inputs) do
        local label = key == "RunLabel" and type(value) == "string" and #value <= 40 and
            value:match("^[a-z0-9][a-z0-9%-]*$") and not value:find("--", 1, true) and value:sub(-1) ~= "-"
        local retention = key == "KeepRuns" and type(value) == "number" and value % 1 == 0 and
            value >= 1 and value <= 2147483647
        local supported = label or retention or common.option(key, value, ctx) or
            (backend.option and backend.option(key, value))
        assert(supported, "unexpected world input " .. key)
    end
    assert(ctx.host == ctx.target and ctx.host_arch == ctx.target_arch, "native-world requires the host target")
    local manifest = common.read_json(path.join(ctx.suite_dir, "suite.json"))
    local records = inventory()
    assert(manifest.schema == 1 and manifest.name == ctx.name and manifest.coordinator == "run.lua" and
           #manifest.cases == 35 and #records == 35, "native-world requires all 35 cases")
    assert(#ctx.cases == (ctx.scope == "suite" and 35 or 1), "incomplete native-world selection")
    local all, selected, by_id = {}, {}, {}
    for index, spec in ipairs(records) do
        local file = "cases/" .. spec.id .. ".json"
        local label = ctx.name .. "/" .. spec.id .. " [" .. file .. "]"
        local entry = manifest.cases[index]
        assert(not ctx.cancelled(), label .. " cancelled")
        assert(entry.id == spec.id and entry.file == file and not by_id[spec.id], label .. " manifest differs")
        local actual = common.read_json(path.join(ctx.suite_dir, file))
        spec.code = "0A-" .. spec.id:match("^([a-z0-9]+)%-"):upper()
        for key, value in pairs(spec) do assert(actual[key] == value, label .. " wrong " .. key) end
        for key in pairs(actual) do assert(spec[key] ~= nil, label .. " unexpected " .. key) end
        local source = path.join(ctx.root, actual.source)
        assert(os.isfile(source) and not os.islink(source), label .. " missing source " .. actual.source)
        if actual.filter then
            local name = actual.filter:match("([%w_]+)$")
            local body = io.readfile(source)
            assert(body:find("#%[test%]%s+fn%s+" .. name .. "%s*%("), label .. " wrong rule " .. actual.source)
        end
        actual.file, actual.index = file, index
        by_id[spec.id] = actual
        table.insert(all, actual.code)
    end
    for index, row in ipairs(ctx.cases) do
        local spec = by_id[row.id]
        assert(spec and row.file == spec.file and (ctx.scope == "case" or spec.index == index),
               "native-world wrong selection " .. tostring(row.id) .. " [" .. tostring(row.file) .. "]")
        table.insert(selected, spec)
    end
    local inventory_file = common.read_json(path.join(ctx.root, "tools/tests/expected.json"))
    local expected
    for _, suite in ipairs(inventory_file.Suites) do
        if suite.Id == "world" then
            assert(not expected and suite.State == "current" and suite.Check == "0A", "ambiguous world inventory")
            expected = suite.Cases
        end
    end
    local function same_set(wanted, actual, name)
        assert(wanted and #wanted == #actual, "wrong inventory size for " .. name)
        local keys = {}
        for _, value in ipairs(wanted) do keys[value] = true end
        for _, value in ipairs(actual) do
            assert(keys[value], "missing or repeated " .. name .. " case " .. value)
            keys[value] = nil
        end
    end
    same_set(expected, all, "world")
    for binary, profile in pairs({wreckshop_world = "world-lib", world = "world-integration"}) do
        local tests = {}
        for _, entry in ipairs(records) do
            if entry.profile == profile then table.insert(tests, entry.filter) end
        end
        same_set(inventory_file.UnitTests[binary], tests, binary)
    end
    return selected, all
end
