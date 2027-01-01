-- The layout reader and batch source snapshot use the same module inventory.
function sources()
    return {
        {file = "game/server/simulation/mod.rs", module = "server::simulation::step_control",
         inventory = "ServerSimulationUnitTests"},
        {file = "game/server/sessions/presentation.rs", module = "server::sessions::presentation::tests",
         inventory = "ServerSessionPresentationUnitTests", modules = {"tests"}},
        {file = "game/server/sessions/profiles.rs", module = "server::sessions::profiles::tests",
         inventory = "ServerSessionProfileUnitTests", modules = {"tests"}},
        {file = "game/server/authority/presentation.rs", module = "server::authority::presentation::tests",
         inventory = "ServerAuthorityPresentationUnitTests", modules = {"tests"}},
        {file = "game/server/live/observations.rs", module = "server::live::observations",
         inventory = "ServerLivePresentationUnitTests", root = true},
        {file = "game/runtime/launch/contact_denial_startup.rs", module = "runtime::launch::contact_denial_startup::tests",
         inventory = "WindowsContactDenialStartupUnitTests", modules = {"tests"}},
        {file = "game/runtime/selection.rs", module = "runtime::selection::tests",
         inventory = "WindowsRuntimeSelectionUnitTests", modules = {"tests"}},
        {file = "game/client/foundry_import/mod.rs", module = "client::foundry_import::tests",
         inventory = "wreckshop", unit_tests = true, modules = {"tests"}},
        {file = "game/client/paired_ready.rs", module = "client::paired_ready::tests",
         inventory = "wreckshop", unit_tests = true, modules = {"tests"}},
        {file = "game/client/play/peer_observation.rs", module = "client::play::peer_observation::tests",
         inventory = "WindowsClientPeerObservationUnitTests", modules = {"tests"}},
        {file = "game/shared/diagnostics/wire.rs", module = "shared::diagnostics::wire::peer_wire_tests",
         inventory = "SharedPeerWireUnitTests", modules = {"peer_wire_tests"}},
        {file = "game/client/play/input.rs", module = "client::play::input::load_witness_tests",
         inventory = "WindowsClientScriptLoadWitnessUnitTests", modules = {"load_witness_tests"}},
        {file = "game/shared/diagnostics/wire.rs", module = "shared::diagnostics::wire::script_load_wire_tests",
         inventory = "WindowsSharedScriptLoadWireUnitTests", modules = {"script_load_wire_tests"}},
        {file = "game/server/sessions/stop.rs", module = "server::sessions::stop::tests",
         inventory = "ServerSessionUnitTests"},
        {file = "game/server/authority/tests.rs", module = "server::authority::tests",
         inventory = "ServerAuthorityUnitTests"},
        {file = "game/server/authority/protocol_diagnostics.rs", module = "server::authority::protocol_diagnostics::tests",
         inventory = "ServerProtocolDiagnosticUnitTests"},
        {file = "game/server/authority/control_files.rs", module = "server::authority::control_files::tests",
         inventory = "ServerControlFileUnitTests"},
        {file = "game/server/authority/control_file_lifecycle_tests.rs", module = "server::authority::control_files::lifecycle_tests",
         inventory = "WindowsServerControlFileLifecycleUnitTests"},
        {file = "game/server/live/construction.rs", module = "server::authority::controls::construction::tests",
         inventory = "WindowsServerRestorationJobUnitTests"},
        {file = "game/server/live/mod.rs", module = "server::live::shutdown_tests",
         inventory = "WindowsServerRestorationStopUnitTests", modules = {"shutdown_tests"}},
        {file = "game/server/authority/controls.rs", module = "server::authority::controls::restoration::tests",
         inventory = "WindowsServerRestorationAdapterUnitTests", modules = {"restoration", "tests"}},
        {file = "game/server/authority/controls.rs", module = "server::authority::controls::adapter_timing_tests",
         inventory = "WindowsServerAdapterTimingUnitTests", modules = {"adapter_timing_tests"}},
        {file = "game/runtime/supervisor.rs", module = "runtime::supervisor::tests",
         inventory = "ServerSupervisorUnitTests", modules = {"tests"},
         additional_inventory = "WindowsServerWorkerLaunchFixtureUnitTests"},
        {file = "game/runtime/launch/protocol_deadline_startup.rs",
         module = "runtime::launch::protocol_deadline_startup::eligible::typed_controls",
         inventory = "WindowsProtocolDeadlineStartupUnitTests", first_visibility = "pub(crate) ",
         modules = {"eligible", "typed_controls"}},
        {file = "game/runtime/supervisor.rs", module = "runtime::supervisor::deadline_selection_controls",
         inventory = "ServerDeadlineSelectionUnitTests", modules = {"deadline_selection_controls"}},
        {file = "game/server/live/worker.rs", module = "server::live::worker::timing_controls",
         inventory = "ServerWorkerDeadlineTimingUnitTests", modules = {"timing_controls"}},
        {file = "game/server/live/mod.rs", module = "server::live::deadline_installer_tests",
         inventory = "WindowsServerDeadlineInstallerUnitTests", modules = {"deadline_installer_tests"}},
        {file = "game/server/live/mod.rs", module = "server::live",
         inventory = "ServerLiveWorkerReadyUnitTests", root = true},
        {file = "game/server/live/timing.rs", module = "server::live::timing::tests",
         inventory = "WindowsServerFirstFenceTimingUnitTests", modules = {"tests"}, panic = "rejects_origin_without_a_committed_tick"},
        {file = "game/server/simulation/solve_probe.rs", module = "server::simulation::solve_probe::tests",
         inventory = "WindowsServerFirstFenceSolveProbeUnitTests", modules = {"tests"}},
        {file = "game/server/simulation/network_cost.rs", module = "server::simulation::network_cost::tests",
         inventory = "ServerNetworkCostUnitTests", modules = {"tests"}},
        {file = "game/server/authority/peer_timing.rs", module = "server::authority::peer_timing::tests",
         inventory = "WindowsServerPeerTimingUnitTests", modules = {"tests"}},
        {file = "game/server/authority/peer_timing.rs", module = "server::authority::peer_timing::native_tests",
         inventory = "WindowsServerNativeTimingUnitTests", modules = {"native_tests"}},
        {file = "game/server/authority/edges.rs", module = "server::authority::edges::peer_bounds",
         inventory = "ServerPeerBoundUnitTests", modules = {"peer_bounds"}},
        {file = "game/server/authority/issuer.rs", module = "server::authority::issuer",
         inventory = "ServerIssuerUnitTests", root = true},
        {file = "game/server/mod.rs", module = "server::startup_cleanup",
         inventory = "ServerStartupCleanupUnitTests", modules = {"startup_cleanup"}},
        {file = "game/server/authority/controls.rs", module = "server::authority::controls::control_log_tests",
         inventory = "WindowsServerControlLogUnitTests", modules = {"control_log_tests"}},
        {file = "game/shared/networking/connection.rs", module = "shared::networking::connection::tests",
         inventory = "SharedConnectionUnitTests", modules = {"tests"}},
        {file = "game/server/sessions/unjoined.rs", module = "server::sessions::unjoined::tests",
         inventory = "ServerUnjoinedUnitTests", modules = {"tests"}},
    }
end

-- The source contract follows rustfmt indentation. Sibling modules are not selectable here.
local function scope(text, spec)
    local lines = {}
    for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do table.insert(lines, line) end
    local first, last, indent = 1, #lines, ""
    for index, name in ipairs(spec.modules or {}) do
        local start, finish
        local visibility = index == 1 and spec.first_visibility or nil
        local declaration = "^" .. indent .. (visibility or ""):gsub("([()])", "%%%1")
            .. "mod " .. name .. "[ \t]*{[ \t]*$"
        for i = first, last do
            if lines[i]:match(declaration) then
                if start then return nil, "duplicate inline module " .. name end
                start = i
            elseif start and not finish and lines[i]:match("^" .. indent .. "}[ \t]*$") then
                finish = i
            end
        end
        if not finish then return nil, "missing inline module " .. name end
        first, last, indent = start + 1, finish - 1, indent .. "    "
    end
    return {lines = lines, first = first, last = last, indent = (spec.modules or spec.root) and indent or "[ \t]*"}
end

-- Return a reason for a rejected declaration so the synthetic controls can require that reason.
function declarations(text, spec)
    local body, problem = scope(text, spec)
    if not body then return nil, spec.file .. ": " .. problem end
    local prefix = "^" .. body.indent
    local unrecognized = spec.module .. " contains an ignored or unrecognized test declaration in " .. spec.file .. "."
    local cases, bound = {}, nil
    for i = body.first, body.last do
        local line = body.lines[i]
        if line:match(prefix .. "#%s*%[%s*ignore%f[^%w_]") then return nil, unrecognized end
        if line:match(prefix .. "#%s*%[%s*test%s*%]") then
            if not line:match(prefix .. "#%[test%]$") then return nil, unrecognized end
            local declaration = i + 1
            local marker = body.lines[declaration] or ""
            local panic = marker:match(prefix .. '#%[should_panic%(expected = "(.*)"%)%]$')
            if panic then
                if not spec.panic or panic:gsub("\\.", ""):find('["\\]') then return nil, unrecognized end
                declaration = declaration + 1
            end
            local name = (body.lines[declaration] or ""):match(prefix .. "fn ([%w_]+)%(")
            if declaration > body.last or not name then return nil, unrecognized end
            if panic then
                if bound or name ~= spec.panic then
                    return nil, spec.module .. " expects the panic annotation only on " .. spec.panic .. "."
                end
                bound = name
            end
            table.insert(cases, spec.module .. "::" .. name)
        elseif line:match(prefix .. "#%s*%[%s*should_panic%f[^%w_]") then
            if i == body.first or not body.lines[i - 1]:match(prefix .. "#%[test%]$") then return nil, unrecognized end
        end
    end
    if spec.panic and bound ~= spec.panic then
        return nil, spec.module .. " expects the panic annotation only on " .. spec.panic .. "."
    end
    return cases
end

function controls()
    local spec = {module = "timing::tests", file = "timing.rs", panic = "rejects_origin"}
    local test = "    #[test]\n"
    local marker = '    #[should_panic(expected = "timing failure")]\n'
    local reject, accept = "    fn rejects_origin() {}\n", "    fn accepts_origin() {}\n"
    local baseline = declarations(test .. marker .. reject .. test .. accept, spec)
    if not baseline or table.concat(baseline, ",") ~= "timing::tests::rejects_origin,timing::tests::accepts_origin" then
        raise("The timing inventory lost the expected panic or the ordinary case.")
    end
    local reason = "timing::tests expects the panic annotation only on rejects_origin."
    for _, text in ipairs({test .. reject .. test .. accept, test .. reject .. test .. marker .. accept}) do
        local cases, err = declarations(text, spec)
        if cases or err ~= reason then raise("A missing or misplaced timing panic was not rejected correctly.") end
    end
    spec.panic = nil
    for _, extra in ipairs({"    #[ignore]\n", marker}) do
        local cases, err = declarations(test .. accept .. test .. extra .. reject, spec)
        if cases or err ~= "timing::tests contains an ignored or unrecognized test declaration in timing.rs." then
            raise("An ignored or unrecognized ordinary test was not rejected correctly.")
        end
    end
end
