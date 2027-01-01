-- Pin the actual inputs to dispatch. The selected domain still validates
-- external artifacts, witness identity, native compiler outputs and logs.
local data = import("data", {rootdir = os.scriptdir(), anonymous = true})

local function add(files, file, label)
    local full = path.normalize(file)
    if os.islink(full) or not os.isfile(full) then raise("Missing or linked source %s", full) end
    files[full] = label or files[full] or true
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
    for _, source in ipairs({"Cargo.toml", "Cargo.lock", "src/main.rs", "src/macos.rs", "src/stdio.rs"}) do
        native(files, root, "tools/pipeline/domains/daybreak/native/" .. source)
    end
    native(files, root, "tools/pipeline/domains/build/private_files.lua")
    include(files, path.join(root,"tools/pipeline/domains/daybreak/native/src"), "**.rs")
    include(files, path.join(root,".cargo"), "**.toml")
    for _, source in ipairs({"private_process.rs", "private_windows.rs", "private_unix.rs"}) do
        native(files, root, "game/shared/networking/connection/" .. source)
    end
end

-- Use the native hold only for the reviewed ordinary primary selections.
local held_harness_suites = {
    ["native-rust-client"] = true,
    ["native-rust-client-inline"] = true,
    ["native-rust-server"] = true,
    ["native-rust-trial-client"] = true,
    ["native-rust-trial-server"] = true,
}

function receipt_holder_eligible(ctx, suite, scope)
    return held_harness_suites[suite] == true and scope == "suite"
        and ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64"
        and ctx.target_arch == "x86_64" and ctx.offline == true and not ctx.diagnostic
        and not ctx.compact_role_publication_sha256 and not ctx.slot and not ctx.data_root
        and not os.getenv("WRECKSHOP_VALIDATION_SLOT")
        and not os.getenv("WRECKSHOP_VALIDATION_JOB") and not os.getenv("WRECKSHOP_VALIDATION_DATA")
        and not os.getenv("WRECKSHOP_VALIDATION_STEP")
end

function receipt_holder_inputs()
    local inputs = {}
    for _, name in ipairs({"process.lua","workspace.lua","maps.lua","client_control.lua","streams.lua",
                           "native/holder.lua","native/Cargo.toml","native/Cargo.lock","native/src/main.rs",
                           "native/src/steady_initial.rs","native/src/steady_initial_protocol.rs",
                           "native/src/group.rs","native/src/hold.rs","native/src/streams.rs",
                           "native/src/streams/windows.rs","native/src/lifecycle.rs","native/src/contact_clock.rs"}) do
        table.insert(inputs,"tools/pipeline/domains/launch/" .. name)
    end
    table.join2(inputs,{"tools/pipeline/backends/windows/launch.lua",
                        "tools/pipeline/backends/windows/launch.rs","tools/windows/zig.rs"})
    return inputs
end

local guest_languages = {"rust","c","cpp","zig","odin","c3","assemblyscript","csharp","luau"}

function guest_inputs(cases)
    local inputs = {
        "Cargo.toml", "Cargo.lock", ".cargo", "game/Cargo.toml", "game/shared/world/Cargo.toml",
        "game/runtime/addon-worker", "game/runtime/bindings", "sdk",
        "tools/tests/suites/native-guests", "tools/tests/suites/native-abi"
    }
    local selected = {}
    for _, row in ipairs(cases or {}) do
        local lang = row.id:match("^([a-z0-9]+)%-shared%-abi%-v2$")
        assert(lang, "Unexpected native guest case identity")
        selected[lang] = true
    end
    for _, lang in ipairs(guest_languages) do
        if not cases or selected[lang] then table.insert(inputs, "addons/" .. lang .. "/movement") end
    end
    if not cases or selected.csharp then
        for _, name in ipairs({"tools/addons/dotnet/bindings.proj", "tools/addons/dotnet/pack/Cargo.toml",
            "tools/addons/dotnet/pack/src", "tools/pipeline/domains/backlog/managed.cs",
            "tools/pipeline/domains/backlog/managed.csproj"}) do
            table.insert(inputs, name)
        end
    end
    return inputs
end

local function pin_inputs(files, root, inputs)
    local build = import("tools.pipeline.domains.build.files", {rootdir=root, anonymous=true})
    for _, name in ipairs(inputs) do
        local dir = path.join(root, name)
        if os.isdir(dir) then
            for _, leaf in ipairs(build.entries(dir)) do native(files, root, name .. "/" .. leaf) end
        else
            native(files, root, name)
        end
    end
end

local discovery_native_suites = {
    ["receipt-refused-world"] = "native-world",
    ["receipt-refused-abi"] = "native-abi",
    ["check-missing-target"] = "native-guests",
    ["nested-checkout"] = "native-guests"
}

local function paired_trial_fixtures(files, root)
    for _, name in ipairs({"Manifest", "References", "zero", "impaired"}) do
        native(files, root, "tools/live/gameplay/paired-fixtures/positive/" .. name .. ".json")
    end
end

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
        if plan.name == "build-cache" and (row.id == "worker-build-streams-lost" or
            row.id == "worker-build-stream-missing-after-success") then
            -- Both cases copy these trees and the inventory reader into their fixture.
            pin_inputs(files, root, {"addons", "experiences"})
            native(files, root, "tools/pipeline/domains/verification/discovery/inventory.lua")
        end
        if plan.name == "native-rust-client-inline" and row.native_source == "game/client/foundry_import/mod.rs" then
            native(files, root, "game/main.rs")
            native(files, root, "game/client/mod.rs")
            native(files, root, "game/client/foundry_import/imported_morphs.rs")
        end
        if plan.name == "native-rust-server" and row.id:match("^worker%-launch%-") then
            native(files, root, "tools/tests/suites/native-rust-server/fixtures/worker_launch_probe.rs")
        end
        if plan.name == "native-rust-server" and row.id == "refused-full-display-step-logs-its-cause" then
            native(files, root, "game/server/live/mod.rs")
        end
        if plan.name == "verification-contract" and row.id == "resume-refuses-unqualified-original" then
            local server = "tools/tests/suites/native-rust-server/"
            local descriptor_path = server .. "cases/entry-absence-and-unsupported-or-mixed-shapes-use-actual-helper.json"
            native(files, root, server .. "suite.json")
            native(files, root, descriptor_path)
            local descriptor = data.read(path.join(root, descriptor_path))
            native(files, root, descriptor.source)
            native(files, root, "game/runtime/launch/protocol_deadline_startup.rs")
        end
        if (plan.name == "layout" and row.id == "required-files") or
           (plan.name == "verification-contract" and row.id == "paired-trial-fixture-input-change") then
            paired_trial_fixtures(files, root)
        elseif plan.name == "gameplay-trial-pair" or plan.name == "gameplay-trial-sources" or
               plan.name == "gameplay-trial-terminal" then
            local spec = data.read(file)
            if not spec.lines and (plan.name ~= "gameplay-trial-terminal" or
                                   spec.operation:sub(1, 9) == "terminal-") then
                paired_trial_fixtures(files, root)
            end
        end
        if (plan.name == "gameplay-rejoin" and data.read(file).mode ~= "reader-contract") or
           (plan.name == "gameplay-simulator" and (plan.scope == "suite" or row.id ~= "unit-duplicate-refusal")) then
            -- Rejoin receipt preparation can fall through to the native reader.
            -- The standalone simulator duplicate control only reads Lua fixtures.
            native(files, root, ".cargo/config.toml")
        end
        local binding_cost = plan.name == "launch-entry" and
            (row.id == "private-helper-binding-cost" or row.id == "private-helper-binding-cost-held")
        if binding_cost then
            native(files, root, "tools/pipeline/domains/daybreak/rejoin_window.lua")
        end
        if binding_cost or (plan.name == "launch-entry" and (row.id == "private-helper-directory-original" or
            row.id == "private-helper-release-stages")) then
            native(files, root, "tools/pipeline/domains/daybreak/connection.lua")
            native(files, root, "tools/pipeline/domains/daybreak/early_ticket.lua")
            native(files, root, "tools/pipeline/domains/daybreak/worker_completion.lua")
            native(files, root, "tools/pipeline/domains/daybreak/control_window.lua")
            native(files, root, "tools/pipeline/domains/daybreak/full_io.lua")
            native(files, root, "tools/pipeline/domains/daybreak/pipe_drain.lua")
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
            native(files, root, "tools/pipeline/domains/gameplay/trial/evidence.lua")
        end
        if plan.name == "launch-entry" and row.id == "daybreak-real-root-ancestry" then
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
        elseif plan.name == "launch-entry" and (row.id == "private-helper-directory-original" or
            row.id == "private-helper-release-stages") then
            private_sources(files, root)
        elseif plan.name == "launch-entry" and
               (row.id == "full-data-normal-ack-drain" or row.id == "full-data-ready-eof-drain") then
            add(files, path.join(dir, "units", "full-data-native-lifecycle.lua"))
            native(files, root, "tools/pipeline/domains/daybreak/pipe_drain.lua")
            private_sources(files, root)
            for _, leaf in ipairs({"wreckshop.exe", "wreckshop.exe.build.json",
                    "wreckshop-worker.exe", "wreckshop-private-files.exe"}) do
                native(files, root, ".data/build/live/server/" .. leaf)
            end
            for _, module in ipairs({"core/base/pipe.lua", "core/base/process.lua",
                    "core/base/bytes.lua", "core/sandbox/modules/import/lib/lua/pcall.lua"}) do
                add(files, path.join(os.programdir(), module), "<xmake>/" .. module)
            end
        elseif plan.name == "launch-entry" and row.id == "cargo-prebuild-evidence" then
            native(files, root, "tools/pipeline/domains/build/cargo.lua")
        elseif plan.name == "launch-entry" and row.id == "trial-helper-layouts" then
            for _, source in ipairs({"domains/launch/trial_rust.lua", "domains/launch/trial_rust_receipt.lua",
                    "domains/build/private_files.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "launch-terminal" and row.id == "session-provider-failure-keeps-code" then
            for _, source in ipairs({"domains/launch/session.lua", "domains/launch/reason.lua", "core/data.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "launch-terminal" and row.id == "launch-failure-keeps-code" then
            for _, source in ipairs({"core/launch.lua", "core/command_options.lua", "core/data.lua",
                    "domains/launch/status.lua", "domains/launch/reason.lua", "domains/launch/outcome.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "launch-entry" and row.id == "ordinary-full-option-refusals" then
            native(files, root, "tools/pipeline/core/command_options.lua")
            native(files, root, "tools/pipeline/domains/daybreak/full.lua")
        elseif plan.name == "launch-entry" and row.id == "host-ready-short-read" then
            native(files, root, "tools/pipeline/domains/daybreak/observations.lua")
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
        elseif plan.name == "launch-entry" and row.id == "refused-role-checked-identity" then
            native(files, root, "tools/pipeline/domains/backlog/common.lua")
        elseif plan.name == "launch-entry" and row.id == "role-input-holder-native" then
            pin_inputs(files, root, receipt_holder_inputs())
            native(files, root, "tools/pipeline/domains/backlog/rust.lua")
            private_sources(files, root)
            native(files, root, ".cargo/config.toml")
            for _, source in ipairs({"tools/pipeline/domains/launch/process.lua",
                                     "tools/pipeline/domains/build/private_files.lua",
                                     "tools/pipeline/backends/windows/launch.rs"}) do
                native(files, root, source)
            end
            for _, source in ipairs({"holder.lua", "Cargo.toml", "Cargo.lock", "src/main.rs", "src/hold.rs",
                                     "src/streams.rs", "src/streams/windows.rs", "src/lifecycle.rs",
                                     "src/contact_clock.rs"}) do
                native(files, root, "tools/pipeline/domains/launch/native/" .. source)
            end
        elseif binding_cost or (plan.name == "launch-entry" and row.id == "role-verification-cost") then
            native(files, root, "tools/pipeline/domains/backlog/common.lua")
            native(files, root, "tools/pipeline/domains/launch/process.lua")
            native(files, root, "Cargo.toml")
            native(files, root, "Cargo.lock")
            native(files, root, "tools/addons/dotnet/pack/Cargo.toml")
            private_sources(files, root)
            for _, source in ipairs({"Cargo.toml", "Cargo.lock", "src/main.rs", "src/streams.rs",
                                    "src/streams/windows.rs", "src/lifecycle.rs", "src/contact_clock.rs"}) do
                native(files, root, "tools/pipeline/domains/launch/native/" .. source)
            end
            native(files, root, "tools/pipeline/backends/windows/launch.rs")
            if binding_cost then
                native(files, root, "tools/pipeline/domains/launch/native/holder.lua")
                native(files, root, "tools/pipeline/domains/launch/native/src/hold.rs")
                -- Keep the published role verifier's source trees frozen through the case verdict.
                pin_inputs(files, root, {".cargo", "game", "tools/pipeline/backends/" .. options.host})
            end
        elseif plan.name == "launch-entry" and
            row.native_source == "tools/tests/suites/launch-entry/fixtures/stream-publication-native.lua" then
            native(files, root, ".cargo/config.toml")
            for _, source in ipairs({"Cargo.toml", "Cargo.lock", "src/main.rs", "src/streams.rs",
                                    "src/streams/windows.rs", "src/lifecycle.rs", "src/contact_clock.rs",
                                    "src/cases/pin_publication.rs", "src/cases/stream_publication.rs",
                                    "src/cases/observation_failure.rs", "src/hold.rs", "src/cases/hold_custody.rs",
                                    "src/steady_initial.rs",
                                    "src/steady_initial_protocol.rs",
                                    "src/steady_initial_inherited_tests.rs",
                                    "src/cases/fixed_original_variants_and_default.rs",
                                    "src/cases/crossed_invalid_and_trailing_fields_refuse.rs",
                                    "src/cases/ordinary_native_modes_do_not_consume_selected_metadata.rs",
                                    "src/cases/inherited_selected_original_a_and_b_close_cleanly.rs",
                                    "src/cases/inherited_default_remains_nul_and_closes_cleanly.rs",
                                    "src/cases/inherited_invalid_nomination_refuses_and_closes_cleanly.rs",
                                    "src/cases/windows_census.rs",
                                    "src/cases/windows_census_accepts_confirmed_exit_after_image_denial.rs",
                                    "src/cases/windows_census_refuses_unproved_exit_after_image_denial.rs",
                                    "src/cases/hold_refuses_inputs_it_cannot_own.rs",
                                    "src/cases/hold_refuses_writes_while_held.rs",
                                    "src/cases/hold_releases_when_its_launcher_is_gone.rs",
                                    "src/cases/hold_reports_an_added_input.rs",
                                    "src/cases/hold_keeps_a_running_image_startable.rs"}) do
                native(files, root, "tools/pipeline/domains/launch/native/" .. source)
            end
            native(files, root, "tools/pipeline/backends/windows/launch.rs")
        end
        if plan.name == "build-target" and row.id == "compact-publication-binding" then
            for _, source in ipairs({"compact.lua", "files.lua", "private_files.lua", "target_fixtures.lua"}) do
                native(files, root, "tools/pipeline/domains/build/" .. source)
            end
        elseif plan.name == "build-target" and (row.id == "source-names" or row.id == "rust-starts-listed") then
            local bridge = "tools/workflow/main"
            native(files, root, bridge .. "/xmake.lua")
            if row.id == "source-names" then
                pin_inputs(files, root, {bridge .. "/Cargo.toml", bridge .. "/Cargo.lock",
                    bridge .. "/README.md", bridge .. "/src", bridge .. "/tests"})
            end
        elseif plan.name == "launch-terminal" and row.id == "worker-interruption-closed-evidence" then
            native(files, root, "tools/pipeline/domains/launch/worker_interruption.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/sources.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
        elseif plan.name == "launch-terminal" and row.id == "early-movement-same-name" then
            native(files, root, "tools/pipeline/domains/daybreak/launch.lua")
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
        elseif plan.name == "launch-terminal" and row.id == "control-hold-window" then
            native(files, root, "tools/pipeline/domains/daybreak/control_window.lua")
            native(files, root, "tools/pipeline/domains/build/private_files.lua")
            native(files, root, "tools/pipeline/domains/daybreak/connection.lua")
        elseif plan.name == "launch-terminal" and row.id == "rejoin-window-hold" then
            native(files, root, "tools/pipeline/domains/daybreak/rejoin_window.lua")
        elseif plan.name == "launch-terminal" and row.id == "early-ticket" then
            native(files, root, "tools/pipeline/domains/daybreak/early_ticket.lua")
            native(files, root, "tools/pipeline/domains/daybreak/connection.lua")
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
            for _, source in ipairs({"daybreak/control_window.lua", "daybreak/pipe_drain.lua",
                                     "daybreak/worker_completion.lua", "gameplay/session/identity.lua",
                                     "gameplay/trial/evidence.lua"}) do
                native(files, root, "tools/pipeline/domains/" .. source)
            end
        elseif plan.name == "launch-terminal" and row.id == "full-provider-retirement-failure" then
            for _, name in ipairs({"launch.lua", "full.lua", "path_guard.lua"}) do
                native(files, root, "tools/pipeline/domains/daybreak/" .. name)
            end
            for _, module in ipairs({"core/sandbox/modules/import/lib/lua/pcall.lua",
                    "core/sandbox/modules/import/lib/lua/error.lua", "core/sandbox/modules/import/lib/lua/next.lua",
                    "core/sandbox/modules/debug.lua", "core/base/json.lua", "core/base/bytes.lua",
                    "core/base/string.lua", "core/base/serialize.lua"}) do
                add(files, path.join(os.programdir(), module), "<xmake>/" .. module)
            end
        elseif plan.name == "launch-terminal" and row.id == "full-b-publication-readiness" then
            native(files, root, "tools/pipeline/domains/daybreak/observations.lua")
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/full_publication.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
            native(files, root, "tools/pipeline/domains/gameplay/trial/evidence.lua")
        elseif plan.name == "launch-terminal" and row.id:match("^worker%-lifetime%-") then
            native(files, root, "tools/pipeline/domains/daybreak/worker_completion.lua")
            native(files, root, "tools/pipeline/domains/launch/worker_lifetimes.lua")
            add(files, path.join(dir, "worker_lifetime_support.lua"))
            for _, source in ipairs({"daybreak/connection.lua", "daybreak/control_window.lua", "daybreak/path_guard.lua", "backlog/common.lua",
                                     "build/private_files.lua", "build/files.lua", "daybreak/launch.lua",
                                     "daybreak/pipe_drain.lua", "gameplay/session/identity.lua",
                                     "launch/status.lua", "launch/native/holder.lua", "daybreak/steady_startup.lua"}) do
                native(files, root, "tools/pipeline/domains/" .. source)
            end
            if row.id == "worker-lifetime-contact-image-wait" then
                native(files, root, "tools/pipeline/domains/daybreak/contact_startup.lua")
                native(files, root, "tools/pipeline/domains/daybreak/observations.lua")
            end
            if row.id == "worker-lifetime-failed-cleanup" then
                native(files, root, "tools/pipeline/domains/daybreak/worker_completion_contract.lua")
            end
            if row.id == "worker-lifetime-failed-cleanup" or row.id == "worker-lifetime-release-report" or
               row.id == "worker-lifetime-role-hold-record" or row.id == "worker-lifetime-release-stages" or
               row.id == "worker-lifetime-contact-image-wait" then
                native(files, root, "tools/pipeline/domains/gameplay/trial/evidence.lua")
            end
            local contact = {
                ["worker-lifetime-contact-anchor-lead"] = {"domains/daybreak/contact_startup.lua",
                    "domains/daybreak/contact_originals.lua", "domains/gameplay/contact/normalize.lua",
                    "domains/gameplay/contact/plan.lua", "domains/gameplay/contact/pin.lua",
                    "domains/gameplay/contact/vector.json", "domains/gameplay/plan/materialize.lua",
                    "domains/gameplay/session/sources.lua"},
                ["worker-lifetime-contact-client-ticks"] = {"domains/daybreak/contact_startup.lua"},
                ["worker-lifetime-contact-images-complete"] = {"domains/gameplay/contact/normalize.lua", "core/data.lua"},
                ["worker-lifetime-contact-image-missing"] = {"domains/gameplay/contact/normalize.lua", "core/data.lua"},
                ["worker-lifetime-contact-image-result"] = {"domains/gameplay/live.lua",
                    "domains/gameplay/contact/normalize.lua", "domains/gameplay/session/identity.lua",
                    "domains/gameplay/session/sources.lua", "domains/gameplay/trial/evidence.lua", "core/data.lua"},
                ["worker-lifetime-contact-read-producer"] = {"domains/daybreak/contact_reads.lua",
                    "domains/gameplay/session/sources.lua", "core/data.lua"}}
            for _, source in ipairs(contact[row.id] or {}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "launch-terminal" and (row.id == "rejoin-owner-sequence" or
               row.id == "trial-baseline-admission-wait" or row.id == "moving-owner-send-window") then
            local own = {["rejoin-owner-sequence"] = {"daybreak/rejoin.lua"},
                         ["trial-baseline-admission-wait"] = {"daybreak/trial_startup.lua",
                             "gameplay/trial/selected_row.lua", "launch/trial_acceptance.lua"},
                         ["moving-owner-send-window"] = {"daybreak/moving_rejoin.lua"}}
            for _, source in ipairs(table.join({"daybreak/observations.lua", "daybreak/path_guard.lua",
                    "gameplay/session/identity.lua", "gameplay/trial/evidence.lua"}, own[row.id])) do
                native(files, root, "tools/pipeline/domains/" .. source)
            end
        elseif plan.name == "gameplay-compare" and row.id == "unrecorded-subject" then
            native(files, root, "tools/pipeline/domains/rendering/evidence.lua")
        elseif plan.name == "gameplay-contact-presenter" and data.read(file).mode == "presenter-native" then
            for _, role in ipairs({"a", "b"}) do
                native(files, root, "game/client/play/cases/presenter_order/presenter_" .. role .. ".txt")
            end
        elseif plan.name == "launch-terminal" and row.id:match("^session%-adapter%-") then
            add(files, path.join(dir, "fixtures", "session-adapter-rejoin.lua"))
            native(files, root, "tools/pipeline/domains/daybreak/session_order.lua")
            native(files, root, "tools/pipeline/domains/gameplay/session/rejoin-plans.json")
            if row.id == "session-adapter-protocol" then
                add(files, path.join(dir, "fixtures", "protocol-provider.lua"))
                native(files, root, "tools/pipeline/domains/daybreak/launch.lua")
                native(files, root, "tools/pipeline/domains/daybreak/protocol.lua")
            elseif row.id == "session-adapter-observation-refusal" then
                native(files, root, "tools/pipeline/domains/daybreak/launch.lua")
                native(files, root, "tools/pipeline/domains/daybreak/worker_completion.lua")
                native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
            end
        elseif plan.name == "launch-terminal" and
               (row.id == "protocol-plan-attempt" or row.id == "protocol-authored-checkpoints") then
            if row.id == "protocol-authored-checkpoints" then
                native(files, root, "tools/pipeline/domains/daybreak/protocol.lua")
            end
            native(files, root, "tools/pipeline/domains/daybreak/plan.lua")
            native(files, root, "tools/pipeline/domains/gameplay/plan/materialize.lua")
            native(files, root, "tools/pipeline/domains/gameplay/plan/stock.json")
            native(files, root, "tools/pipeline/core/data.lua")
        elseif plan.name == "launch-terminal" and row.id == "protocol-deadline-host-controls" then
            for _, source in ipairs({"domains/daybreak/launch.lua", "domains/daybreak/observations.lua",
                    "domains/daybreak/path_guard.lua", "domains/daybreak/plan.lua",
                    "domains/daybreak/session_order.lua", "domains/launch/capture.lua",
                    "domains/launch/session.lua", "domains/gameplay/plan/stock.json",
                    "domains/gameplay/plan/materialize.lua", "domains/gameplay/session/identity.lua",
                    "domains/gameplay/session/sources.lua", "domains/gameplay/trial/evidence.lua",
                    "core/data.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
            for _, module in ipairs({"core/sandbox/modules/import/lib/lua/next.lua",
                    "core/sandbox/modules/import/lib/lua/pcall.lua", "core/base/json.lua",
                    "core/base/bytes.lua", "core/base/string.lua", "core/base/serialize.lua"}) do
                add(files, path.join(os.programdir(), module), "<xmake>/" .. module)
            end
        elseif plan.name == "launch-terminal" and row.id == "steady-mode-table" then
            for _, source in ipairs({"domains/daybreak/steady_startup.lua", "domains/launch/collection.lua",
                    "domains/gameplay/session/identity.lua", "domains/gameplay/trial/evidence.lua", "core/data.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "launch-terminal" and row.id == "h11-recovery-tail-wait" then
            native(files, root, "tools/pipeline/domains/daybreak/launch.lua")
            native(files, root, "tools/pipeline/domains/gameplay/plan/stock.json")
            native(files, root, "tools/pipeline/core/data.lua")
        elseif plan.name == "launch-terminal" and row.id == "h11-startup-selection" then
            for _, source in ipairs({"domains/launch/capture.lua", "domains/launch/status.lua",
                    "domains/gameplay/session/sources.lua", "domains/gameplay/plan/stock.json", "core/data.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "launch-terminal" and
               (row.id == "clean-stop-publication-cutoff" or row.id == "full-data-owner-drain") then
            if row.id == "full-data-owner-drain" then
                native(files, root, "tools/pipeline/domains/daybreak/full_io.lua")
                native(files, root, "tools/pipeline/domains/daybreak/pipe_drain.lua")
                for _, module in ipairs({"core/sandbox/modules/import/lib/lua/next.lua",
                        "core/sandbox/modules/import/lib/lua/setmetatable.lua",
                        "core/sandbox/modules/pairs.lua"}) do
                    add(files, path.join(os.programdir(), module), "<xmake>/" .. module)
                end
            else
                native(files, root, "tools/pipeline/domains/daybreak/launch.lua")
            end
            for _, module in ipairs({"core/sandbox/modules/import/lib/lua/error.lua",
                    "core/sandbox/modules/import/lib/lua/pcall.lua",
                    "core/base/string.lua", "core/base/serialize.lua"}) do
                add(files, path.join(os.programdir(), module), "<xmake>/" .. module)
            end
        elseif plan.name == "launch-terminal" and row.id == "startup-stop-preserves-failure" then
            native(files, root, "tools/pipeline/domains/daybreak/launch.lua")
            native(files, root, "tools/pipeline/domains/daybreak/rejoin_window.lua")
            native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
        elseif plan.name == "launch-terminal" and row.id == "manifest-failure-preserves-primary" then
            native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
            native(files, root, "tools/pipeline/domains/gameplay/trial/evidence.lua")
        elseif plan.name == "discovery" and row.id == "guest-timeout" then
            -- These inputs are mandatory for the ordinary and slot controls,
            -- even when a broader domain listing finds no matching file.
            for _, source in ipairs({
                "tools/pipeline/domains/verification/discovery/fixture.lua",
                "tools/pipeline/domains/verification/discovery/sandbox.lua",
                "tools/pipeline/domains/backlog/abi.lua",
                "tools/pipeline/domains/backlog/common.lua",
                "tools/pipeline/domains/backlog/guest_timeout.lua",
                "tools/pipeline/domains/backlog/timeout_lease.lua",
                "tools/pipeline/domains/build/process.lua",
                "tools/tests/suites/native-abi/cases/guest-wire-order.lua",
                "tools/tests/suites/native-abi/cases/guest-recovery-totals.lua",
                "tools/tests/suites/native-abi/cases/guest-terminal.lua"
            }) do
                native(files, root, source)
            end
        elseif plan.name == "gameplay-d29" and (row.id == "full-display-input-from-closed-run" or
               row.id == "full-display-input-selected-exercise") then
            for _, source in ipairs({"domains/rendering/full_display_input.lua", "domains/gameplay/session/identity.lua",
                    "domains/gameplay/session/sources.lua", "domains/gameplay/trial/evidence.lua", "core/data.lua"}) do
                native(files, root, "tools/pipeline/" .. source)
            end
        elseif plan.name == "gameplay-movement" and row.id == "early-movement-executed-bytes" then
            add(files, path.join(dir, "units", "early-movement-executed-bytes.lua"))
        end
        if row.file:match("%.json$") then
            local declaration = data.read(file)
            if not data.is_object(declaration) then raise("Expected one case object in %s", file) end
            if plan.name == "launch-fixtures" and row.id == "barrier-evidence" then
                assert(declaration.siblings == nil, "Unexpected producers for direct barrier evidence")
                native(files, root, "tools/pipeline/domains/daybreak/barrier_evidence_cases.lua")
                native(files, root, "tools/pipeline/domains/daybreak/barrier_evidence.lua")
            elseif plan.name == "launch-fixtures" and row.id == "contact-review" then
                assert(declaration.siblings == nil, "Unexpected producers for direct contact review")
                native(files, root, "tools/pipeline/domains/gameplay/contact/review_cases.lua")
                native(files, root, "tools/pipeline/domains/gameplay/contact/review.lua")
                native(files, root, "tools/pipeline/domains/launch/contact_clock.lua")
            elseif plan.name == "launch-fixtures" and row.id == "selected-row-envelope" then
                assert(declaration.siblings == nil, "Unexpected producers for direct selected row envelope")
                native(files, root, "tools/pipeline/domains/gameplay/trial/selected_row.lua")
            elseif plan.name == "launch-fixtures" and row.id == "selected-original-acceptance" then
                assert(declaration.siblings == nil, "Unexpected producers for direct selected original acceptance")
                native(files, root, "tools/pipeline/domains/launch/trial_acceptance.lua")
                native(files, root, "tools/pipeline/domains/daybreak/trial_startup.lua")
            elseif plan.name == "launch-fixtures" and row.id == "contact-host-revalidation" then
                assert(declaration.siblings == nil, "Unexpected producers for direct contact Host revalidation")
                for _, source in ipairs({
                    "contact/live.lua", "contact/lifecycle.lua", "contact/plan.lua", "contact/pin.lua",
                    "contact/vector.json", "contact/order.lua", "contact/physical.lua", "contact/presenter.lua",
                    "plan/materialize.lua", "session/sources.lua", "session/identity.lua", "trial/evidence.lua"
                }) do
                    native(files, root, "tools/pipeline/domains/gameplay/" .. source)
                end
            elseif plan.name == "launch-fixtures" and row.id == "contact-join" then
                assert(declaration.siblings == nil, "Unexpected producers for direct contact join")
                for _, source in ipairs({
                    "contact/live.lua", "contact/lifecycle.lua", "contact/plan.lua", "contact/pin.lua",
                    "contact/vector.json", "contact/order.lua", "contact/physical.lua", "contact/presenter.lua",
                    "plan/materialize.lua", "session/sources.lua", "session/identity.lua", "trial/evidence.lua"
                }) do
                    native(files, root, "tools/pipeline/domains/gameplay/" .. source)
                end
                native(files, root, "tools/pipeline/domains/launch/contact_inputs.lua")
                native(files, root, "tools/pipeline/domains/daybreak/contact_originals.lua")
                native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
            elseif plan.name == "launch-fixtures" and row.id == "selected-row-source-change" then
                assert(declaration.siblings == nil, "Unexpected producers for direct selected row source change")
                native(files, root, "tools/pipeline/domains/gameplay/trial/live.lua")
            elseif plan.name == "launch-fixtures" and row.id == "selected-row-producer-boundary" then
                assert(declaration.siblings == nil, "Unexpected producers for direct selected row producer boundary")
                native(files, root, "tools/pipeline/domains/daybreak/trial_startup.lua")
                native(files, root, "tools/pipeline/domains/gameplay/trial/selected_row.lua")
                native(files, root, "tools/pipeline/domains/launch/trial_acceptance.lua")
                native(files, root, "tools/pipeline/domains/daybreak/path_guard.lua")
                native(files, root, "tools/pipeline/domains/gameplay/session/identity.lua")
            elseif plan.name == "launch-fixtures" then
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
    -- The slot-backed native children can only refuse. Their copied and
    -- owner-side pins must retain the same bounded inventory during replay.
    if not os.getenv("WRECKSHOP_VALIDATION_SLOT") then
        if plan.name == "native-guests" then pin_inputs(files, root, guest_inputs(plan.cases))
        elseif plan.name == "native-abi" then pin_inputs(files, root, guest_inputs()) end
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
    -- The Windows backend files wait through the build process helper.
    native(files, root, "tools/pipeline/domains/build/process.lua")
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
    if plan.name == "gameplay-replacement" then
        native(files, root, ".cargo/config.toml")
    end
    if plan.name == "rendering-display" or plan.name == "rendering-performance" or
       plan.name == "rendering-physics" or plan.name == "rendering-frames" or
       plan.name == "rendering-timing" or plan.name == "rendering-frame-evidence" or
       plan.name == "rendering-frame-native" then
        native(files, root, ".cargo/config.toml")
        -- The binary and its libtest harness compile every suite inventory.
        for _, suite in ipairs({"display", "performance", "timing", "physics", "frames", "frame-evidence"}) do
            native(files, root, "tools/tests/suites/rendering-" .. suite .. "/suite.json")
        end
    end
    if plan.name == "rendering-display" then
        for _, file in ipairs({"plan/materialize.lua", "plan/stock.json", "plan/display.json", "plan/pins.json",
                               "plan/receipt.json", "plan/annotation.json", "compare/checkpoints.json"}) do
            native(files, root, "tools/pipeline/domains/gameplay/" .. file)
        end
    end
    if plan.name == "rendering-foundry" then
        local foundry = path.join(root, "tools/foundry")
        include(files, path.join(foundry, "blender"), "**.py")
        include(files, path.join(foundry, "validation"), "**.py")
        native(files, root, "tools/foundry/blender/blender_manifest.toml")
        native(files, root, "tools/foundry/blender/README.md")
        native(files, root, "LICENSES/MIT.txt")
    end
    if receipt_holder_eligible(options, plan.name, plan.scope) then
        pin_inputs(files, root, receipt_holder_inputs())
    end
    if game_harness[plan.name] or plan.name == "layout" then private_sources(files, root) end
    if plan.name == "native-rust-client" or plan.name == "native-rust-client-inline" then
        -- Rust compiles the shared startup tests before applying either harness's exact filter.
        native(files, root, "game/runtime/startup.rs")
        if options.host == "windows" then
            native(files, root, "tools/pipeline/domains/launch/native/src/steady_initial_protocol.rs")
            native(files, root, "tools/pipeline/domains/launch/native/src/cases/fixed_original_variants_and_default.rs")
            native(files, root, "tools/pipeline/domains/launch/native/src/cases/crossed_invalid_and_trailing_fields_refuse.rs")
            native(files, root, "game/client/steady_projection.rs")
        end
        native(files, root, "game/runtime/cases/startup/a_task_cancelled_before_it_ran_counts_until_its_values_drop.rs")
    end
    if options.host == "windows" and not options.slot and
       (plan.name == "native-rust-client" or plan.name == "native-rust-client-inline" or
        plan.name == "native-rust-trial-client") then
        -- The client harness embeds these literals before libtest applies its filter.
        for _, role in ipairs({"a", "b"}) do
            native(files, root, "game/client/play/cases/presenter_order/presenter_" .. role .. ".txt")
        end
    end
    if options.host == "windows" and not options.slot and
       (plan.name == "native-rust-client" or plan.name == "native-rust-client-inline" or
        plan.name == "native-rust-trial-client" or plan.name == "native-rust-server" or
        plan.name == "native-rust-trial-server") then
        include(files, path.join(root, "game/cases/main"), "**.rs")
        -- Keep the game crate's embedded Movement documents pinned through final readback.
        for _, name in ipairs({"experience.toml", "shared/profile.toml", "client/profile.toml", "server/profile.toml"}) do
            native(files, root, "experiences/movement/" .. name)
        end
        for _, lang in ipairs(guest_languages) do
            for _, name in ipairs({"addon.toml", "client/profile.toml", "server/profile.toml"}) do
                native(files, root, "addons/" .. lang .. "/movement/" .. name)
            end
        end
    end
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
        local watched, addon = false, false
        for _, row in ipairs(plan.cases) do
            watched = watched or row.id == "changed-shared-input" or row.id == "changed-package-input" or row.id == "unrelated-change"
            addon = addon or row.id == "unknown-addon-cli" or row.id == "removed-language"
            if row.id == "duplicate-experience-path" then pin_inputs(files, root, {"addons", "experiences"}) end
        end
        if watched then
            native(files, root, "sdk/languages/csharp/Tick.cs")
            local provider = import("tools.pipeline.domains.build.freshness", {rootdir=root, anonymous=true})
            local inventory = data.read(path.join(root, "tools/tests/expected.json"))
            for _, item in ipairs(inventory.Packages) do
                if item.Id == "movement-rust" or item.Id == "movement-c" then
                    pin_inputs(files, root, provider.guest_inputs(options, item))
                end
            end
            pin_inputs(files, root, {"experiences", "README.md"})
        end
        if addon then pin_inputs(files, root, {"addons"}) end
        local registry = import("registry", {rootdir=os.scriptdir(), anonymous=true})
        for _, row in ipairs(plan.cases) do
            if row.id == "stage1-fixture-case-drift" then
                native(files, root, "tools/tests/suites/rendering-performance/suite.json")
                local rejoin_dir = path.join(root, "tools/tests/suites/gameplay-rejoin")
                local rejoin = registry.read(rejoin_dir)
                add(files, path.join(rejoin_dir, "suite.json"))
                for _, case in ipairs(rejoin.cases) do add(files, path.join(rejoin_dir, case.file)) end
            end
            if row.id == "layout-inputs-stale" then
                local layout = registry.select_cases({registry.read(path.join(root, "tools/tests/suites/layout"))},
                                                     {"layout/required-files"})[1]
                collect(options, layout, files)
            end
            if row.id == "runtime-key-refresh" then
                local provider = import("tools.pipeline.domains.build.freshness", {rootdir=root, anonymous=true})
                for _, profile in ipairs({"luau", "dotnet"}) do
                    pin_inputs(files, root, provider.runtime_inputs(options.host, profile))
                end
            elseif row.id == "receipt-refused-world" then
                -- Match the world snapshot taken before the deliberately refusing resolver.
                pin_inputs(files, root, {".cargo", "game/Cargo.toml", "game/runtime/addon-worker/Cargo.toml",
                    "tools/addons/dotnet/pack/Cargo.toml", "game/shared/world"})
            elseif row.id == "receipt-refused-startup" then
                local startup_dir = "tools/tests/suites/launch-startup"
                local startup = registry.read(path.join(root, startup_dir))
                pin_inputs(files, root, {startup_dir .. "/suite.json", startup_dir .. "/run.lua",
                    ".cargo/config.toml",
                    "experiences/blank/tests/validation.toml", "experiences/blank/tests/expected/startup.txt",
                    "game/runtime/startup.rs"})
                for _, case in ipairs(startup.cases) do native(files, root, startup_dir .. "/" .. case.file) end
            end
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
        for _, row in ipairs(plan.cases) do
            if row.id == "required-files" then
                local inventory = data.read(path.join(root, "tools/tests/expected.json"))
                for _, source in ipairs(inventory.Files) do native(files, root, source) end
            elseif row.id == "registered-sources" then
                local registry = import("registry", {rootdir=os.scriptdir(), anonymous=true})
                local entry = registry.read(path.join(root, "tools/tests/suites/launch-entry"))
                local adapter = registry.select_cases({entry}, {"launch-entry/stream-publication-original-open-snapshot"})[1]
                local source = adapter.cases[1].native_source
                assert(source == "tools/tests/suites/launch-entry/fixtures/stream-publication-native.lua",
                       "Wrong declared launch-entry stream adapter")
                native(files, root, source)
                native(files, root, "tools/tests/suites/build-consumers-built/suite.json")
                native(files, root, "tools/tests/suites/build-run-history/suite.json")
            end
        end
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
        native(files, root, "game/client/mod.rs")
        native(files, root, "game/client/foundry_import/imported_morphs.rs")
        native(files, root, "game/main.rs")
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
        for _, row in ipairs(plan.cases) do
            if row.id == "launch-fixture-producer-inventory" then
                local registry = import("registry", {rootdir=os.scriptdir(), anonymous=true})
                local suite = registry.read(path.join(root, "tools/tests/suites/launch-fixtures"))
                add(files, path.join(suite.suite_dir, "suite.json"))
                for _, fixture in ipairs(suite.cases) do add(files, path.join(suite.suite_dir, fixture.file)) end
                for _, probe in ipairs(registry.select_cases({suite}, {
                    "launch-fixtures/rejoin-plans-and-receipts",
                    "launch-fixtures/observations-and-projection-rows",
                    "launch-fixtures/performance-and-h11-rows",
                    "launch-fixtures/contact-host-revalidation"
                })) do
                    collect(options, probe, files)
                end
                local replacement = registry.read(path.join(root, "tools/tests/suites/gameplay-replacement"))
                local simulator = registry.read(path.join(root, "tools/tests/suites/gameplay-simulator"))
                for _, probe in ipairs(registry.select_cases({replacement, simulator}, {
                    "gameplay-replacement/concurrent-matched-observations",
                    "gameplay-simulator/identity",
                    "gameplay-simulator/unit-duplicate-refusal"
                })) do
                    collect(options, probe, files)
                end
                break
            end
        end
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
    local lifecycle_helper = plan.name == "build-notices" or plan.name == "build-validation-lifecycle" or
                             plan.name == "build-website"
    if options.host == "windows" and not options.slot and not os.getenv("WRECKSHOP_VALIDATION_SLOT") then
        for _, row in ipairs(plan.cases) do
            if (plan.name == "launch-startup" and row.id == "linked-package") or
               (plan.name == "discovery" and row.id == "receipt-refused-startup") or
               (plan.name == "build-target" and (row.id == "record-link" or
                row.id == "install-replaces-unrecorded" or row.id == "compile-linked-toolchain" or
                row.id == "compile-linked-linker")) then
                lifecycle_helper = true
                break
            end
        end
    end
    if lifecycle_helper then
        local package = "tools/pipeline/domains/build/lifecycle-native/"
        for _, source in ipairs({"Cargo.toml", "Cargo.lock", "src/main.rs", "src/fixture_target.rs",
                                 "src/storage.rs", "src/inventory.rs", "src/slots.rs", "src/driver.rs",
                                 "src/private_image.rs", "src/scenarios.rs",
                                 "src/website.rs", "src/notices.rs"}) do
            native(files, root, package .. source)
        end
        if options.host ~= "windows" then native(files, root, package .. "src/unix_driver.rs") end
        native(files, root, ".cargo/config.toml")
    end
    if plan.name == "build-notices" then
        local selected = {}
        for _, row in ipairs(plan.cases) do selected[row.id] = true end
        for _, id in ipairs({"rust-list", "rust-texts", "website-list", "upstream-revisions",
                             "tool-versions", "website-bundle"}) do
            if selected[id] then native(files, root, "THIRD-PARTY-NOTICES.md"); break end
        end
        if selected["tool-versions"] or selected["rust-list"] then
            native(files, root, "tools/pipeline/backends/windows/rust.json")
        end
        if selected["tool-versions"] then native(files, root, "tools/pipeline/backends/windows/packages.json") end
        if selected["website-list"] or selected["website-bundle"] then
            native(files, root, "website/package-lock.json")
        end
        if selected["website-bundle"] then native(files, root, "LICENSES/third-party/website-bundle.txt") end
        if selected["rust-texts"] then native(files, root, "LICENSES/third-party/rust-crates.txt") end
        if selected["rust-list"] or selected["rust-texts"] then
            for _, name in ipairs({"Cargo.toml", "Cargo.lock", ".cargo/config.toml"}) do native(files, root, name) end
            for _, dir in ipairs({"game", "tools/addons/dotnet/pack"}) do
                add(files, path.join(root, dir, "Cargo.toml"))
                include(files, path.join(root, dir), "**/Cargo.toml")
            end
            include(files, path.join(root, "engine"), "**/Cargo.toml")
        end
    end
    if plan.name == "build-dotnet-pack" then
        local pack = import("tools.pipeline.domains.build.pack", {rootdir=root, anonymous=true})
        pin_inputs(files, root, pack.input_paths())
    end
    if plan.name == "build-consumers-built" or plan.name == "build-run-history" then
        native(files, root, "tools/tests/suites/build-consumers/inventory.json")
    end
    if plan.name == "build-consumers-built" then
        native(files, root, "tools/tests/suites/build-consumers/consumers.json")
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
        -- The copied discovery refusal stops without reading the normal package graph.
        if not os.getenv("WRECKSHOP_VALIDATION_SLOT") or options.slot then
            local experiences, addons = path.join(root, "experiences"), path.join(root, "addons")
            include(files, experiences, "*/experience.toml")
            include(files, addons, "*/*/addon.toml")
            include(files, experiences, "*/shared/profile.toml")
            for _, realm in ipairs({"client", "server"}) do
                include(files, experiences, "*/" .. realm .. "/profile.toml")
                include(files, addons, "*/*/" .. realm .. "/profile.toml")
            end
        end
    end
end

-- Resume certification for server cases must cover the shared harness code,
-- beyond the selected physical leaf. The master measures this cohort once
-- before dispatch and once when settling the run, not once per selector.
function native_resume_cohort(options)
    local build = import("tools.pipeline.domains.build.files", {rootdir=options.root, anonymous=true})
    local paths = {"Cargo.toml", "Cargo.lock", ".cargo", "game", "engine", "addons", "experiences",
                   "tools/pipeline/core", "tools/pipeline/domains/backlog", "tools/pipeline/domains/build",
                   "tools/pipeline/backends/" .. options.host, "tools/pipeline/domains/daybreak/native",
                   "tools/addons/dotnet/pack/Cargo.toml"}
    if options.host == "windows" then table.insert(paths,"tools/windows/zig.rs") end
    return build.fingerprint(build.snapshot(options.root,paths)):upper()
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
        local label = supplied and "<input-file>" or
                      type(files[file]) == "string" and files[file] or
                      path.relative(file, options.root):gsub("\\", "/")
        table.insert(result, {path = label, sha256 = digest:upper()})
    end
    if options.native_resume_cohort and plan.name == "native-rust-server" and plan.scope == "case" then
        table.insert(result, {path="<native-server-cohort>",sha256=options.native_resume_cohort})
    end
    return result
end

-- A reusable case in an ordinary suite gets the same source closure as its
-- explicit selector. The master still keeps the full original suite closure.
function case_plan(plan, row)
    assert(plan.scope == "suite" or plan.scope == "case", "Expected a registered case plan")
    return {name=plan.name, scope="case", suite_dir=plan.suite_dir, coordinator=plan.coordinator,
            cases={row}, selector=plan.name .. "/" .. row.id, manifest_digest=plan.manifest_digest}
end

function capture_case(options, plan, row)
    return capture(options, case_plan(plan, row))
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
