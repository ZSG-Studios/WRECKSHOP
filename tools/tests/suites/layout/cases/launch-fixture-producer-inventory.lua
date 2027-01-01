-- Check direct and nested launch-fixture selection without opening a lease or a process.
function check(ctx)
    local opts = {rootdir=ctx.root, anonymous=true}
    local producers = import("tools.pipeline.core.slot_producers", opts)
    local options = import("tools.pipeline.core.command_options", opts)
    local data = import("tools.pipeline.core.data", opts)
    local registry = import("tools.pipeline.core.registry", opts)
    local protected = import("lib.lua.pcall", {anonymous=true})
    local suite = producers.registration(ctx.root)
    local counts = data.read(path.join(ctx.root, "tools/tests/expected.json")).RegisteredCounts
    local direct, edges, rows = 0, 0, 0
    local native_routes = {
        ["rendering-display"] = "3-2", ["rendering-performance"] = "5-1",
        ["rendering-physics"] = "5-2", ["gameplay-rejoin"] = "8-1"
    }
    local native_ordinals, native_count = {}, 0
    for group_index, row in ipairs(suite.cases) do
        local spec = data.read(path.join(suite.suite_dir, row.file))
        local siblings = producers.producer_inventory(spec, row.id)
        if siblings then
            for child_index, sibling in ipairs(siblings) do
                local child = registry.read(path.join(ctx.root, "tools/tests/suites", sibling.name))
                assert(#child.cases == counts[child.name], "Changed registered count for " .. child.name)
                assert(#sibling.rows == #child.cases, "Changed producer count for " .. child.name)
                for i, declared in ipairs(sibling.rows) do
                    assert(declared.id == child.cases[i].id, "Changed producer order for " .. child.name)
                end
                edges = edges + 1
                rows = rows + #sibling.rows
                if native_routes[sibling.name] then
                    local ordinal = group_index .. "-" .. child_index
                    assert(native_routes[sibling.name] == ordinal and not native_ordinals[ordinal],
                           "Changed native fixture target ordinal for " .. sibling.name)
                    native_ordinals[ordinal] = true
                    native_count = native_count + 1
                end
            end
        else
            direct = direct + 1
            local plan = {name=suite.name, scope="case", suite_dir=suite.suite_dir, cases={row}}
            options.check_suite_tools(ctx, plan, {}, {plan})
            local ok, reason = protected(options.check_suite_tools, ctx, plan, {Linker="unexpected"}, {plan})
            assert(not ok and tostring(reason):find("Unexpected tools for a data-only fixture", 1, true),
                   "Direct fixture accepted native tools")
            local listed, why = protected(producers.producer_inventory, {id=row.id, siblings=data.array()}, row.id)
            assert(not listed and tostring(why):find("Direct fixture cannot declare producers", 1, true),
                   "Direct fixture accepted a producer list")
        end
    end
    assert(direct == 8 and edges == 13 and rows == 414, "Changed launch-fixture producer inventory")
    assert(native_count == 4, "Missing native fixture target ordinal")

    -- Bind the registered data-only control to the production selected-slot
    -- target, active capability and Cargo guard without starting a lease.
    local layout = ctx.layout
    local slot_file = "tools/pipeline/core/slot_producers.lua"
    local slot_source = layout.source(ctx, slot_file)
    for _, fragment in ipairs({
        'path.join(ctx.data_root, "build")',
        'path.join(build, "f")',
        'path.join(fixture_targets, ctx.run_id .. "-" .. row_index .. "-" .. ordinal)',
        'not os.exists(target) and not os.islink(target)',
        'not os.islink(build) and not os.islink(fixture_targets)',
        'assert(target and native_fixture(child.name), "Fixture has no native build")',
        '"--target-dir",target,"--bin","ws-gameplay-evidence"',
        'cargo(child, active, target, e, args, opts)',
        'driver.fixture_cargo, child.fixture_native_target = nil, nil',
        'assert(argv[i] == arg, "Wrong fixture Cargo argument " .. i)'
    }) do layout.contains(slot_source, fragment, slot_file) end
    layout.pattern(slot_source, "child%.fixture_native_target = function%(%)%s+active%(%)%s+return target", slot_file)
    layout.contains((slot_source:gsub("%s+", " ")),
                    'path.join(domain,"rendering/native/Cargo.toml"),"--target-dir", target,"--target"', slot_file)
    for _, caller in ipairs({
        "tools/pipeline/domains/rendering/runner.lua",
        "tools/pipeline/domains/gameplay/session/checks.lua"
    }) do layout.contains(layout.source(ctx, caller), "ctx.fixture_native_target", caller) end

    if ctx.host == "windows" then
        -- Longest path suffix in the six original never-executed build
        -- scripts, with the Windows executable extension and NUL budget.
        local script = "debug/build/cpufeatures/6a898e55e249b5de/out/build_script_build.exe"
        local slot = "validation-" .. string.rep("a", 24)
        local root = path.join(ctx.root, ".data", "tmp", slot, "build", "f")
        local targets = {}
        for _, run in ipairs({string.rep("a", 32), string.rep("b", 32)}) do
            for ordinal in pairs(native_ordinals) do
                local target = path.join(root, run .. "-" .. ordinal)
                assert(not targets[target], "Native fixture targets share an attempt directory")
                targets[target] = true
                assert(#path.join(target, script) + 1 <= 260, "Selected Cargo build-script path exceeds Windows budget")
            end
        end
    end
    local listed, why = protected(producers.producer_inventory, {id="trace-verdicts"}, "trace-verdicts")
    assert(not listed and tostring(why):find("Missing fixture producer inventory", 1, true),
           "Nested fixture accepted a missing inventory")
    local sources = import("tools.pipeline.core.verification_sources", opts)
    local rejoin = registry.read(path.join(ctx.root, "tools/tests/suites/gameplay-rejoin"))
    local config = ".cargo/config.toml"
    local digest = hash.sha256(path.join(ctx.root, config)):upper()
    local function config_pin(manifest, selector, expected)
        local plan = registry.select_cases({manifest}, {manifest.name .. "/" .. selector})[1]
        local count = 0
        for _, source in ipairs(sources.capture(ctx, plan)) do
            if source.path == config then
                assert(source.sha256 == digest, "Wrong Cargo config digest for " .. selector)
                count = count + 1
            end
        end
        assert(count == expected, "Wrong Cargo config pin count for " .. selector)
    end
    config_pin(rejoin, "admission-at-deadline", 1)
    config_pin(rejoin, "final-retirement-order", 0)
    local replacement = registry.read(path.join(ctx.root, "tools/tests/suites/gameplay-replacement"))
    local simulator = registry.read(path.join(ctx.root, "tools/tests/suites/gameplay-simulator"))
    config_pin(replacement, "concurrent-matched-observations", 1)
    config_pin(simulator, "identity", 1)
    config_pin(simulator, "unit-duplicate-refusal", 0)
    config_pin(suite, "rejoin-plans-and-receipts", 1)
    config_pin(suite, "observations-and-projection-rows", 1)
    config_pin(suite, "performance-and-h11-rows", 1)
    config_pin(suite, "contact-host-revalidation", 0)
    return true
end
