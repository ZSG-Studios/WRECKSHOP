-- Pin selector order independently of the manifest, including the second client role.
local pcall = import("lib.lua.pcall",{anonymous=true})
local bytes = import("core.base.bytes", {anonymous = true})
local maps = import("maps", {rootdir = os.scriptdir(), anonymous = true})
local client_pin = "CC3C212538534A79067AD4516897EBDA57453F88CDE3A9BCC57F1127A027BE30"
local roles = {"client", "server", "incompatible-client"}
local contracts = {
    client = {count = 25, pin = client_pin, features = "client,gameplay-trial"},
    server = {count = 46, pin = "159C1C1EABAEF6B6029DFAF3E8DE7B6FACD065A7945B2BBFE1FC12067766E190",
              features = "server,gameplay-trial"},
    ["incompatible-client"] = {count = 25, pin = client_pin, features = "test-incompatible-client,gameplay-trial"}
}

local modules = {
    ["runtime::launch::gameplay"] = "game/runtime/launch/gameplay.rs",
    ["runtime::launch::gameplay_entry"] = "game/runtime/launch/gameplay_entry.rs",
    ["runtime::launch::gameplay_entry::files"] = "game/runtime/launch/gameplay_files.rs",
    ["runtime::launch::gameplay_entry::fixture"] = "game/runtime/launch/gameplay_fixture.rs",
    ["runtime::launch::gameplay_entry::native"] = "game/runtime/launch/gameplay_native.rs",
    ["runtime::launch::gameplay_entry::wire"] = "game/runtime/launch/gameplay_wire.rs",
    ["shared::networking::gameplay"] = "game/shared/networking/gameplay.rs",
    ["client::play::input::receipt_tests"] = "game/client/play/input.rs",
    ["shared::trial::application"] = "game/shared/trial/cases/application/",
    ["shared::trial::gameplay_input"] = "game/shared/trial/cases/gameplay_input/",
    ["shared::trial::trial_ledger"] = "game/shared/trial/cases/trial_ledger/",
    ["server::authority::trial_observer"] = "game/server/authority/cases/trial_observer_tests/",
    ["server::live::gameplay"] = "game/server/live/cases/gameplay/",
    ["server::live::trial_application"] = "game/server/live/cases/trial_application/",
    ["server::live::observations::trial_writer_tests"] = "game/server/live/cases/observations/"
}

local function source(ctx, spec, label)
    local prefix, name = spec.test:match("^(.+)::([%w_]+)$")
    local module = prefix:gsub("::tests$", "")
    local mapped = assert(modules[module], label .. " has no native source")
    if mapped:sub(-1) == "/" then mapped = mapped .. name .. ".rs" end
    local declaration
    if module == "server::live::observations::trial_writer_tests" then
        declaration = "game/server/live/observations.rs"
    end
    assert(spec.source == mapped and spec.declaration == declaration, label .. " source differs from " .. mapped)
    local filename = path.join(ctx.root, declaration or mapped)
    assert(os.isfile(filename) and not os.islink(filename), label .. " missing declaration " .. filename)
    local text = io.readfile(filename)
    assert(text:match("%f[%a_]fn%s+" .. name .. "%s*%("), label .. " missing " .. spec.test .. " in " .. filename)
    if declaration then
        local include = 'include!("cases/observations/' .. name .. '.rs")'
        local body = path.join(ctx.root, mapped)
        assert(text:find(include, 1, true) and os.isfile(body) and not os.islink(body) and os.filesize(body) > 0,
               label .. " missing included body " .. mapped)
    end
end

local function inventory(ctx, data, legacy)
    local inputs = ctx.inputs
    assert(ctx.name == "launch-trial-rust" and ctx.offline == true and inputs.Offline == true,
           "Use offline test-live-trial-rust with an exact selected role.")
    for key in pairs(inputs) do assert(key == "Offline" or key == "Role", "Unknown Rust trial input " .. key) end
    if legacy or inputs.Role ~= nil then
        assert(contracts[inputs.Role], "Use offline test-live-trial-rust with an exact selected role.")
        assert(legacy or ctx.scope == "case", "Full launch-trial-rust requires all three roles")
    end
    if legacy then
        assert(ctx.scope == "role" and #ctx.cases == contracts[inputs.Role].count, "Incomplete trial role selection")
    else
        assert((ctx.scope == "case" and #ctx.cases == 1) or (ctx.scope == "suite" and #ctx.cases == 96),
               "Expected one exact Rust trial case or the complete suite")
    end
    local expected = data.read(path.join(ctx.root, "tools/tests/expected.json")).TrialRustUnitTests
    local manifest = data.read(path.join(ctx.suite_dir, "suite.json"))
    assert(manifest.schema == 1 and manifest.name == ctx.name and manifest.coordinator == "run.lua" and
           #manifest.cases == 96, "Invalid launch-trial-rust inventory")
    local selection, batches, index = {}, {}, 0
    for _, role in ipairs(roles) do
        local contract, tests = contracts[role], expected[role]
        assert(data.is_array(tests) and #tests == contract.count and
               hash.sha256(bytes(table.concat(tests, "\n"))):upper() == contract.pin,
               "Gameplay trial test inventory differs for " .. role)
        local batch = {role = role, features = contract.features, cases = {}, by_name = {}}
        local seen = {}
        for _, test in ipairs(tests) do
            index = index + 1
            local id = role .. "-" .. test:match("::([%w_]+)$"):gsub("_", "-")
            local row, file = manifest.cases[index], "cases/" .. id .. ".json"
            local label = ctx.name .. "/" .. id .. " [" .. file .. "]"
            assert(not seen[id] and row and row.id == id and row.file == file, label .. " missing or displaced")
            seen[id] = true
            local selected = (legacy and role == inputs.Role) or
                (not legacy and (ctx.scope == "suite" or ctx.cases[1].id == id))
            if selected then
                assert(not ctx.cancelled(), label .. " cancelled before batch preparation")
                assert(not inputs.Role or role == inputs.Role, label .. " selected role differs")
                local requested = ctx.cases[legacy and (#batch.cases + 1) or ctx.scope == "suite" and index or 1]
                assert(requested and requested.id == id and requested.file == file, label .. " selection differs")
                local spec = data.read(path.join(ctx.suite_dir, file))
                assert(spec.id == id and spec.test == test and spec.role == role, label .. " native selector differs")
                source(ctx, spec, label)
                assert(row.native_source == spec.declaration, label .. " included body has a different declaration")
                local entry = {id = id, file = file, test = test, source = spec.source, declaration = spec.declaration}
                table.insert(batch.cases, entry)
                batch.by_name[test], selection[id] = entry, batch
            end
        end
        if #batch.cases > 0 then batches[role] = batch end
    end
    assert(not maps.empty(selection), "No exact Rust trial selector matched")
    return selection, batches
end

local function primary(ctx, process)
    local options = {rootdir = ctx.root, anonymous = true}
    local platform = import("tools.pipeline.core.platform", options)
    local p = platform.resolve(ctx.root, ctx.host, ctx.target, ctx.host_arch, ctx.target_arch)
    assert(p.can_execute and import("tools.pipeline.backends." .. p.host .. ".launch", options).trial_rust() and
           not os.getenv("WRECKSHOP_VALIDATION_SLOT") and not os.getenv("WRECKSHOP_FIXTURE_TASK") and
           not os.getenv("WRECKSHOP_FIXTURE_RUN"), "Selected gameplay Rust tests require the primary Windows x64 target.")
    return process.environment(ctx)
end

local function batch_run(ctx, data, batch)
    local options = {rootdir = ctx.root, anonymous = true}
    local reader = import("tools.pipeline.domains.launch.trial_rust_receipt", options)
    local process = import("tools.pipeline.domains.launch.process", options)
    local dir = path.join(ctx.work_dir, "batch-" .. batch.role)
    assert(not os.exists(dir) and not os.islink(dir), "Preserving prior Rust batch evidence")
    os.mkdir(dir)
    local assets = path.join(dir, "assets")
    os.mkdir(assets)
    local build_root = path.join(ctx.root, ".data/build")
    local target = path.join(build_root, "live/gameplay-trial/targets", batch.role)
    local flags = {"cargo", "test", "--locked", "--offline", "--profile", "dev", "--color", "never", "--message-format=json",
                   "-p", "wreckshop", "--bin", "wreckshop", "--no-default-features", "--features", batch.features,
                   "--target-dir", target, "--", "--exact"}
    for _, entry in ipairs(batch.cases) do
        assert(not ctx.cancelled(), ctx.name .. "/" .. entry.id .. " cancelled before batch")
        table.insert(flags, entry.test)
    end
    data.write(path.join(dir, "request.json"), {role = batch.role, features = batch.features, cases = batch.cases,
                                               scope = ctx.scope, target = target, result = "incomplete"})
    local capture = path.join(dir, "process")
    local out = path.join(capture, "stdout.log")
    local result
    try {
        function()
            local env = primary(ctx, process)
            local private = import("tools.pipeline.domains.build.private_files", options)
            local backend = import("tools.pipeline.backends." .. ctx.host .. ".launch", options)
            -- Build receives Cargo arguments without the executable. Keep the
            -- supervisor's original argv, including every exact selector.
            local argv = {}
            for i = 2, #flags do table.insert(argv, flags[i]) end
            local deps = private.harness(ctx, env, argv, target)
            assert(deps == path.join(target, "debug/deps"), "Missing native trial harness directory")
            -- Build writes its receipt beside the output location. The
            -- supervisor owns both streams inside this fresh directory.
            local handoff = {stdout = capture, envs = {BEVY_ASSET_ROOT = assets, CARGO_BUILD_BUILD_DIR = build_root}}
            assert(not ctx.cancelled(), "Cancelled before Cargo")
            result = private.with_harness(ctx, env, deps, handoff, function(isolated)
                local receipt = data.read(path.join(dir, "private-files.json"))
                assert(receipt.target == env.target_triple and receipt.sha256 and
                       receipt.sha256 == isolated.envs.WRECKSHOP_PRIVATE_HELPER_SHA256,
                       "Trial helper receipt differs from the supervised environment")
                local observed = process.run(ctx, {
                    argv = flags, cwd = ctx.root, dir = capture, timeout_ms = 86400000, envs = isolated.envs
                })
                assert(observed.code == 0 and observed.timed_out == false and not ctx.cancelled(), "Cargo did not finish cleanly")
                local harness = reader.confirm(ctx, data, batch, target, env.exe_suffix, observed.stdout, observed.stderr)
                assert(backend.canonical(path.directory(harness.image):gsub("\\", "/")) ==
                       backend.canonical(deps:gsub("\\", "/")), "Trial harness did not run beside its packaged helper")
                harness.privateHelperSha256 = receipt.sha256
                return harness
            end)
            assert(env.private_test and env.private_test.sha256 == result.privateHelperSha256 and not ctx.cancelled(),
                   "Missing or changed trial helper after Cargo")
        end,
        catch {function(reason)
            local failed = {}
            local saved = pcall(function()
                if os.isfile(out) then
                    for line in io.readfile(out):gmatch("[^\r\n]+") do
                        local entry = batch.by_name[line:match("^test ([%w_:]+) %.%.%. FAILED$")]
                        if entry then
                            table.insert(failed, ctx.name .. "/" .. entry.id .. " [" .. entry.file .. "] " ..
                                         entry.source .. " " .. entry.test)
                        end
                    end
                end
                data.write(path.join(dir, "failure.json"), {result = "fail", role = batch.role, failed = data.array(failed)})
            end)
            local suffix = saved and "" or "; could not record failed native selectors"
            raise("%s/%s [%s] %s %s%s", ctx.name, batch.role, dir, table.concat(failed, ", "), tostring(reason), suffix)
        end}
    }
    data.write(path.join(dir, "verified.json"), {role = batch.role, cases = batch.cases, harness = result})
    print("Selected Rust test image SHA-256 %s", result.sha256)
    print("Passed %d exact %s gameplay-trial Rust tests.", #batch.cases, batch.role)
    return result
end

function run(ctx)
    local options = {rootdir = ctx.root, anonymous = true}
    local data = import("tools.pipeline.core.data", options)
    local suite = import("tools.pipeline.domains.launch.suite", options)
    local selection = inventory(ctx, data, false)
    return suite.run(ctx, 96, function(current, row, spec, case_dir)
        local batch = assert(selection[row.id], "Unregistered Rust trial case")
        local entry = batch.by_name[spec.test]
        assert(entry and spec.role == batch.role and entry.id == row.id and entry.source == spec.source and
               entry.declaration == spec.declaration, "Rust trial selector changed after preparation")
        if not batch.result then batch.result = batch_run(current, data, batch) end
        return {role = batch.role, native_test = entry.test, native_source = entry.source,
                declaration = entry.declaration, image_sha256 = batch.result.sha256,
                private_helper_sha256 = batch.result.privateHelperSha256}
    end)
end

-- Compatibility selection dispatches one exact role and cannot earn a full-suite verdict.
function run_role(ctx)
    local data = import("tools.pipeline.core.data", {rootdir = ctx.root, anonymous = true})
    local _, batches = inventory(ctx, data, true)
    local batch = batches[ctx.inputs.Role]
    return batch_run(ctx, data, batch)
end
