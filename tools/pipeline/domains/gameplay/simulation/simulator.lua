local function reviewed(ctx, pins, common)
    for file, expected in pairs(pins.inputs) do
        assert(common.digest(path.join(ctx.root, file)) == expected, "simulator input differs: " .. file)
    end
end

local function harness_layouts(ctx, spec, native, data)
    local layouts = spec.harnessLayouts
    if spec.id ~= "unit-identity-and-empty" then
        assert(layouts == nil, "unexpected simulator harness layout controls")
        return
    end
    assert(data.is_array(layouts) and #layouts == 11, "incomplete simulator harness layout controls")
    local observed, seen = {}, {}
    local json = import("core.base.json", {anonymous=true})
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local crate = path.join(ctx.root, "tools/tests/multiplayer/simulator")
    for _, row in ipairs(layouts) do
        assert(type(row.id) == "string" and not seen[row.id] and type(row.path) == "string" and
               (row.suffix == "" or row.suffix == ".exe") and type(row.accepted) == "boolean",
               "invalid simulator harness layout control")
        local state = {target_dir=path.join(ctx.work_dir, "layout-fixture"),
                       triple="x86_64-pc-windows-gnullvm", suffix=row.suffix}
        local debug = path.join(state.target_dir, state.triple, "debug")
        local executable = path.absolute(path.join(debug, row.path), ctx.root):gsub("\\", "/")
        local units = row.units ~= false
        local artifact = {
            reason="compiler-artifact", target={name="wreckshop-test-simulator", kind=data.array({"bin"}),
                                               src_path=path.join(crate, "main.rs")},
            profile={test=units}, features=data.array(), manifest_path=path.join(crate, "Cargo.toml"),
            executable=executable, filenames=data.array({row.otherFilename and
                path.join(debug, row.otherFilename) or executable})
        }
        local record = json.encode(artifact, {pure=true}) .. "\n" ..
            json.encode({reason="build-finished", success=true}, {pure=true})
        local ok, result = pcall(function() return native.artifact(record, ctx, state, units, data) end)
        if row.accepted then
            assert(ok and result == executable, "simulator harness layout differs: " .. row.id)
        else
            local reason = row.otherFilename and "simulator executable differs from Cargo artifact filenames"
                or (units and "wrong simulator harness output" or "wrong simulator command output")
            assert(not ok and tostring(result):find(reason, 1, true),
                   "simulator harness layout refusal differs: " .. row.id)
        end
        seen[row.id] = true
        observed[row.id] = ok
    end
    return observed
end

local function unit(ctx, state, spec, witness, native, data, common)
    local selector = witness.select_unit(spec)
    local layouts = harness_layouts(ctx, spec, native, data)
    local filter = ctx.scope == "case" and selector or nil
    local text, record = native.capture(ctx, state, "units", filter, data, common)
    local results = witness.read_units(text, filter)
    local matches = 0
    for _, name in ipairs(results) do if name == selector then matches = matches + 1 end end
    assert(matches == 1 and not state.units[selector], "missing or repeated native simulator unit " .. selector)
    state.units[selector] = true
    return {selector = selector, native_source = spec.native_source, passed = #results, filtered = 4 - #results,
            executed = results, native = record, harnessLayouts = layouts}
end

local function reader(ctx, state, spec, witness, native, data, common)
    local text
    if ctx.scope == "suite" then
        local count = 0
        for _ in pairs(state.units) do count = count + 1 end
        assert(count == 4, "full simulator reader control requires four witnessed units")
        text = native.capture(ctx, state, "units", nil, data, common)
    end
    return witness.duplicate_control(spec, text)
end

local function command(ctx, state, spec, witness, native, data, common, root)
    local expected = {
        ["identity"] = "identity", ["unsupported-command-refusal"] = "unsupported",
        ["baseline-witness"] = "self-test", ["seeded-witness"] = "self-test",
        ["reject-missing-newline"] = "self-test", ["reject-wrapped-config"] = "self-test",
        ["reject-wrapped-report"] = "self-test"
    }
    assert(expected[spec.id] == spec.command and spec.native_source == "tools/tests/multiplayer/simulator/main.rs",
           "wrong simulator command or native source")
    local controls = {
        ["reject-missing-newline"] = "strip-newline", ["reject-wrapped-config"] = "wrap-config",
        ["reject-wrapped-report"] = "wrap-report"
    }
    if spec.command == "self-test" then
        local profile = spec.id == "baseline-witness" and "baseline" or "seeded"
        local operation = controls[spec.id] and "reader" or "witness"
        assert(spec.operation == operation and spec.profile == profile and spec.mutation == controls[spec.id],
               "wrong profile or reader control")
    end
    local oracle = data.read(path.join(root, "qa4.json"))
    local text, record = native.capture(ctx, state, spec.command, nil, data, common)
    assert(record.exitCode == spec.exitCode, "simulator command exit differs")
    local refusal = witness.check_command(spec, text, oracle, data, common)
    return {command = spec.command, profile = spec.profile, native_source = spec.native_source,
            native = record, refusal = refusal}
end

function exercise(ctx, spec, work, data, common, root, state)
    local pinsfile = path.join(root, "pins.json")
    if not state.pins then
        state.digest = common.digest(pinsfile)
        assert(state.digest == "18DCAFECEFC9DAF1D8D78EE349F298D9138533EF0B94AC8C778001E0ABAF8298", "unreviewed simulator input inventory")
        state.pins = data.read(pinsfile)
        state.units = {}
    end
    reviewed(ctx, state.pins, common)
    local witness = import("witness", {rootdir = root, anonymous = true})
    local native = import("native", {rootdir = root, anonymous = true})
    local evidence
    if spec.operation == "native-unit" then
        evidence = unit(ctx, state, spec, witness, native, data, common)
    elseif spec.operation == "unit-reader" and spec.id == "unit-duplicate-refusal" then
        evidence = reader(ctx, state, spec, witness, native, data, common)
    else
        evidence = command(ctx, state, spec, witness, native, data, common, root)
    end
    reviewed(ctx, state.pins, common)
    assert(common.digest(pinsfile) == state.digest, "simulator pin inventory changed")
    if state.images and spec.id == ctx.cases[#ctx.cases].id then
        native.finish(state, common)
    end
    evidence.pinsSha256, evidence.scope = state.digest, ctx.scope
    return evidence
end
