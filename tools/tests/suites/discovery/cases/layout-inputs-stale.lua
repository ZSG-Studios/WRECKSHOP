function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir = f.checkout(ctx, work_dir, {"Cargo.toml", "Cargo.lock", ".cargo", "tools/tests/expected.json", "xmake.lua"})
    local manifest = "engine/wasmtime/crates/wasmtime/Cargo.toml"
    f.write(path.join(dir, manifest), '[package]\nname = "wasmtime"\n')
    local paths = {"Cargo.toml", "Cargo.lock", ".cargo", "engine", "tools", "xmake.lua"}
    local before = evidence.snapshot(dir, paths)
    assert(evidence.changed(dir, before, paths) == "current")
    for _, name in ipairs({manifest, ".cargo/config.toml", "Cargo.lock"}) do
        local file = path.join(dir, name)
        local bytes = io.readfile(file, {encoding="binary"})
        if name == manifest then os.rm(file) else f.write(file, bytes .. "\n# changed") end
        assert(evidence.changed(dir, before, paths) == "stale: " .. (name == manifest and "engine" or name), "not stale after changing " .. name)
        f.write(file, bytes)
    end
    assert(evidence.changed(dir, before, paths) == "current")
    local registry = import("core.registry", {rootdir = base, anonymous = true})
    local sources = import("core.verification_sources", {rootdir = base, anonymous = true})
    local pcall = import("lib.lua.pcall", {anonymous = true})
    local layout_suite_path = "tools/tests/suites/layout"
    local layout_suite = registry.read(path.join(ctx.root, layout_suite_path))
    local plan = registry.select_cases({layout_suite}, {"layout/required-files"})[1]
    local frozen = sources.capture(ctx, plan)
    local pins = {}
    for _, entry in ipairs(frozen) do pins[entry.path] = entry end
    for _, name in ipairs({
        "game/server/live/ordinary_full.rs",
        "game/server/live/full_display_handoff.rs",
        "game/runtime/launch/fixture_owned.rs",
        "game/runtime/launch/ordinary_full_fixture.rs",
        "game/runtime/launch/fixture_io_owner.rs",
        "game/runtime/launch/ordinary_full_startup.rs"
    }) do
        local entry = assert(pins[name], "Missing layout receipt source: " .. name)
        assert(entry.sha256 == hash.sha256(path.join(ctx.root, name)):upper(),
               "Wrong layout receipt digest: " .. name)
    end

    local contact = "tools/pipeline/domains/launch/contact.lua"
    local contact_pin = assert(pins[contact], "Missing contact helper receipt source: " .. contact)
    assert(contact_pin.sha256 == hash.sha256(path.join(ctx.root, contact)):upper(),
           "Wrong contact helper receipt digest")
    local inputs = {}
    local copied = {}
    for _, entry in ipairs(frozen) do
        table.insert(inputs, entry.path)
        copied[entry.path] = true
    end
    -- The copied declaration is read in full before selecting required-files.
    for _, case in ipairs(layout_suite.cases) do
        local source = layout_suite_path .. "/" .. case.file
        if not copied[source] then table.insert(inputs, source) end
    end
    -- Beside the case folder, not inside it: a slot is deep and the longest copied source name is long.
    local fixture_root = f.checkout(ctx, path.join(path.directory(work_dir), "lis"), inputs)
    local fixture = {root = fixture_root, host = ctx.host, target = ctx.target}
    local fixture_plan = registry.select_cases({
        registry.read(path.join(fixture_root, layout_suite_path))
    }, {"layout/required-files"})[1]
    local layout = import("domains.verification.layout", {rootdir = base, anonymous = true})
    local contact_file = path.join(fixture_root, contact)
    local bytes = io.readfile(contact_file, {encoding = "binary"})
    local decoy = path.join(fixture_root, "wrong-route", "contact.lua")
    f.write(decoy, bytes)
    os.rm(contact_file)
    assert(os.isfile(decoy) and not os.exists(contact_file), "Wrong-path fixture was not prepared")
    local accepted, reason = pcall(layout.source, fixture, contact)
    assert(not accepted and tostring(reason):find("Missing source file: " .. contact, 1, true),
           "Layout accepted a same-named contact helper at the wrong path")
    os.rm(decoy)
    f.write(contact_file, bytes)
    layout.source(fixture, contact)

    local phase = "during WS-120 contact helper control"
    sources.check(fixture, fixture_plan, frozen, phase)
    local fixture_frozen = sources.capture(fixture, fixture_plan)
    f.write(contact_file, bytes .. "\n-- changed contact helper fixture\n")
    accepted, reason = pcall(sources.check, fixture, fixture_plan, fixture_frozen, phase)
    local expected = "Registered inputs changed " .. phase .. " for layout [" .. contact .. "]"
    assert(not accepted and tostring(reason):find(expected, 1, true),
           "Layout source check accepted changed contact helper bytes: " .. tostring(reason))
    f.write(contact_file, bytes)
    layout.source(fixture, contact)
    sources.check(fixture, fixture_plan, fixture_frozen, phase)

    local name = "game/runtime/launch/fixture_io_owner.rs"
    pins[name].sha256 = string.rep("0", 64)
    local ok, err = pcall(sources.check, ctx, plan, frozen, "during WS-108 stale pin control")
    assert(not ok and tostring(err):find("[" .. name .. "]", 1, true),
           "Layout source check accepted a stale digest for " .. name)
    return true
end
