-- Keep ownership independent of server-groups.json. Re-pinning two swapped
-- groups must not silently change which tests a focused selector requests.
local parts = {
    timing = {"ServerSessionUnitTests", "ServerSimulationUnitTests",
              "WindowsServerFirstFenceTimingUnitTests", "WindowsServerFirstFenceSolveProbeUnitTests",
              "ServerNetworkCostUnitTests"},
    presentation = {"ServerSessionPresentationUnitTests", "ServerAuthorityPresentationUnitTests",
                    "ServerLivePresentationUnitTests", "WindowsContactDenialStartupUnitTests",
                    "SharedPeerWireUnitTests", "WindowsSharedScriptLoadWireUnitTests",
                    "ServerSessionProfileUnitTests"},
    ["protocol-diagnostics"] = {"ServerProtocolDiagnosticUnitTests"},
    ["control-files"] = {"ServerControlFileUnitTests", "ServerIssuerUnitTests", "ServerStartupCleanupUnitTests",
                         "SharedConnectionUnitTests", "WindowsServerControlLogUnitTests",
                         "ServerUnjoinedUnitTests"},
    lifecycle = {"WindowsServerControlFileLifecycleUnitTests"},
    ["restoration-job"] = {"WindowsServerRestorationJobUnitTests"},
    ["restoration-stop"] = {"WindowsServerRestorationStopUnitTests"},
    ["restoration-adapter"] = {"WindowsServerRestorationAdapterUnitTests"},
    ["adapter-timing"] = {"WindowsServerAdapterTimingUnitTests", "ServerSupervisorUnitTests",
                          "ServerLiveWorkerReadyUnitTests", "WindowsProtocolDeadlineStartupUnitTests",
                          "ServerDeadlineSelectionUnitTests", "ServerWorkerDeadlineTimingUnitTests"},
    ["peer-timing"] = {"WindowsServerPeerTimingUnitTests"},
    ["native-timing"] = {"WindowsServerNativeTimingUnitTests"},
    ["applied-input"] = {"ServerAuthorityUnitTests", "ServerPeerBoundUnitTests"},
    ["deadline-fixtures"] = {"WindowsServerDeadlineInstallerUnitTests", "WindowsServerWorkerLaunchFixtureUnitTests"}
}

local runtime_server_inventories = {
    ServerSupervisorUnitTests = true,
    WindowsProtocolDeadlineStartupUnitTests = true,
    ServerDeadlineSelectionUnitTests = true,
    WindowsServerWorkerLaunchFixtureUnitTests = true,
}

local worker_launch_gate = '#[cfg(all(feature = "server", not(feature = "client"), windows, target_arch = "x86_64", debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]'
local worker_launch_files = {
    ["cases/supervisor/worker_launch_drops_selected_host_operand_on_initial_and_replacement.rs"] = true,
    ["cases/supervisor/worker_launch_preserves_ordinary_environment_on_initial_and_replacement.rs"] = true,
    ["cases/supervisor/worker_launch_selection_respects_platform_key_casing.rs"] = true,
}

local contact_startup = "game/runtime/launch/contact_denial_startup.rs"
local presenter_test = "contact_denial_decoded_originals_select_typed_presenters"
local presenter_leaf = "cases/contact_denial_startup/" .. presenter_test:gsub("_", "-") .. ".rs"
local presenter_gate = '#[cfg(feature = "client")]'
local presenter_inventory = "WindowsContactDenialPresenterSelectionUnitTests"

-- Preserve the existing declaration rules after expanding each individual test.
local function case_source(ctx, file, source, role)
    local parent = assert(file:match("^(.*)/[^/]+$"))
    local lines, included, previous = {}, {}, ""
    for line in (source .. "\n"):gmatch("([^\n]*)\n") do
        local indent, relative = line:match('^([ \t]*)include!%("([^"]+)"%);[ \t]*$')
        if relative and relative:sub(1, 6) == "cases/" then
            assert(relative:match("^cases/[%w_/%-]+%.rs$") and not relative:find("//", 1, true),
                "Invalid Rust case path in " .. file)
            assert(not included[relative], "Repeated Rust case path in " .. file .. ": " .. relative)
            included[relative] = true
            local body = ctx.layout.source(ctx, parent .. "/" .. relative)
            local selected = true
            if file == contact_startup then
                local server = relative:match("^cases/contact_denial_startup/server%-") ~= nil
                local expected_role = server and "server" or "client"
                local gate = server and '#[cfg(all(feature = "server", not(feature = "client")))]'
                    or '#[cfg(any(feature = "client", not(feature = "server")))]'
                local name = assert(body:match("#%[test%]%s+fn%s+(contact_denial_[%w_]+)%s*%("),
                                    "Expected a ContactDenial test in " .. relative)
                if relative == presenter_leaf then gate = presenter_gate end
                local prefix = "cases/contact_denial_startup/" .. (server and "server-" or "")
                assert(relative == prefix .. name:gsub("_", "-") .. ".rs" and previous == indent .. gate,
                       "Wrong ContactDenial role, name or gate for " .. relative)
                selected = expected_role == role
            elseif file == "game/server/live/timing.rs" and relative:match("^cases/timing/") then
                local windows = indent .. '#[cfg(target_os = "windows")]'
                local panic_case = "cases/timing/rejects_origin_without_a_committed_tick.rs"
                if relative == "cases/timing/startup_probe_captures_zero_fence_and_first_solve.rs" then
                    assert(not previous:match("^%s*#%[cfg"), "Portable timing case gained a platform gate")
                else
                    assert(relative == panic_case or
                        relative == "cases/timing/real_hold_preserves_new_arrivals_and_both_solves.rs" or
                        relative == "cases/timing/stalled_tick_recorder_preserves_committed_lane_and_solves.rs",
                        "Unexpected first-fence timing case path " .. relative)
                    assert(previous == windows, "Missing Windows timing gate for " .. relative)
                end
                if relative == panic_case then
                    ctx.layout.contains(body, '#[test]\n#[should_panic(expected = "H11 start has debt")]', relative)
                end
            elseif file == "game/runtime/supervisor.rs" and relative:match("^cases/supervisor/") then
                local windows_only = relative == "cases/supervisor/lifetime_short_write_never_finishes_the_record.rs"
                    or relative == "cases/supervisor/a_confined_worker_is_bounded_and_ends_with_its_job.rs"
                if worker_launch_files[relative] then
                    assert(previous == indent .. worker_launch_gate, "Missing Windows worker launch fixture gate")
                elseif windows_only then
                    assert(previous == indent .. "#[cfg(windows)]", "Missing Windows supervisor lifetime gate")
                else
                    assert(not previous:match("^%s*#%[cfg"), "Unexpected supervisor case platform gate")
                end
            elseif role then
                local expected_role = relative:match("^cases/wire/server/") and "server" or "client"
                local expected_prefix = expected_role == "server" and "cases/wire/server/" or "cases/wire/"
                assert(relative:match("^" .. expected_prefix .. "[%w_]+%.rs$") and
                    previous == indent .. '#[cfg(feature = "' .. expected_role .. '")]',
                    "Wrong role for shared wire source " .. relative)
                selected = expected_role == role
            end
            if selected then
                for body_line in (body .. "\n"):gmatch("([^\n]*)\n") do
                    table.insert(lines, indent .. body_line)
                end
            end
        else
            table.insert(lines, line)
        end
        previous = line
    end
    return table.concat(lines, "\n")
end

local function peer_wire_controls(ctx, wire)
    local names = {"committed_game_peer_row_preserves_full_width_identity",
                   "ambiguous_game_peer_row_contains_no_inferred_identity"}
    local source = "game/shared/diagnostics/wire.rs"
    for _, role in ipairs({"client", "server"}) do
        local other = role == "client" and "server" or "client"
        local folder = role == "server" and "cases/wire/server/" or "cases/wire/"
        for _, name in ipairs(names) do
            local leaf = folder .. name .. ".rs"
            local gate = '    #[cfg(feature = "' .. role .. '")]'
            local include = '    include!("' .. leaf .. '");'
            local first = assert(wire:find(gate .. "\n" .. include, 1, true), "Missing peer-wire binding " .. leaf)
            local wrong = '    #[cfg(feature = "' .. other .. '")]'
            local changed = wire:sub(1, first - 1) .. wrong .. wire:sub(first + #gate)
            local failure
            try {function() case_source(ctx, source, changed, role) end,
                 catch {function(err) failure = tostring(err) end}}
            assert(failure and failure:find("Wrong role for shared wire source " .. leaf, 1, true),
                   "Peer-wire wrong-role control did not refuse " .. leaf)
        end
    end

    local inventory = ctx.inventory
    local shared = "SharedPeerWireUnitTests"
    for _, host in ipairs({"linux", "macos"}) do
        ctx.layout.same({shared}, inventory.HostUnitGroups[host], host .. " extra workspace unit groups")
        local server = inventory[inventory.NativeServerUnitTestsByHost[host]]
        local count = 0
        for _, group in ipairs(server.groups) do
            if group == shared then count = count + 1 end
        end
        assert(count == 1, "Expected one shared peer-wire group in " .. host .. " server inventory")
    end
end

local function contact_presenter_controls(ctx, source)
    local gate = "    " .. presenter_gate
    local include = '    include!("' .. presenter_leaf .. '");'
    local first, last = source:find(gate .. "\n" .. include, 1, true)
    assert(first, "Missing client-only ContactDenial presenter declaration")
    local before, after = source:sub(1, first - 1), source:sub(last + 1)
    local wrong_shared = '    #[cfg(any(feature = "client", not(feature = "server")))]'
    local wrong_server = '    #[cfg(all(feature = "server", not(feature = "client")))]'
    local wrong_gate = "Wrong ContactDenial role, name or gate for " .. presenter_leaf
    for _, control in ipairs({
        {wrong_gate, wrong_shared .. "\n" .. include},
        {wrong_gate, wrong_server .. "\n" .. include},
        {wrong_gate, include},
        {"Repeated Rust case path in " .. contact_startup .. ": " .. presenter_leaf,
         gate .. "\n" .. include .. "\n" .. gate .. "\n" .. include},
    }) do
        local failure
        try {function() case_source(ctx, contact_startup, before .. control[2] .. after, "client") end,
             catch {function(err) failure = tostring(err) end}}
        assert(failure and failure:find(control[1], 1, true),
               failure or ("Accepted ContactDenial presenter declaration: " .. control[1]))
    end

    local count = 0
    for _, group in ipairs(ctx.inventory.HostUnitGroups.windows) do
        if group == presenter_inventory then count = count + 1 end
    end
    assert(count == 1, "Expected one Windows ContactDenial presenter unit group")
end

local function check_roles(ctx, wire)
    local l = ctx.layout
    l.contains(wire, "#[cfg(test)]\nmod peer_wire_tests {", "shared portable peer wire")
    l.contains(wire, "#[cfg(all(test, windows, debug_assertions))]\nmod script_load_wire_tests {",
        "shared Windows script wire")
    local peer = "game/client/play/mod.rs"
    l.contains(l.source(ctx, peer), "#[cfg(all(windows, debug_assertions))]\nmod peer_observation;", peer)
    local input = "game/client/play/input.rs"
    l.contains(l.source(ctx, input), "#[cfg(all(test, windows, debug_assertions))]\nmod load_witness_tests {", input)
    local startup = "game/runtime/launch/mod.rs"
    l.contains(l.source(ctx, startup), "#[cfg(all(windows, debug_assertions))]\npub(crate) mod contact_denial_startup;", startup)
end

function check(ctx, row, work_dir)
    local rust = import("domains.verification.layout_rust", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
    rust.controls()
    peer_wire_controls(ctx, ctx.layout.source(ctx, "game/shared/diagnostics/wire.rs"))
    local wanted, selected, prefixes = {}, {}, {}
    for _, spec in ipairs(rust.sources()) do
        local source = ctx.layout.source(ctx, spec.file)
        local roles = {false}
        if spec.file == "game/shared/diagnostics/wire.rs" then
            check_roles(ctx, source)
            roles = {"client", "server"}
        elseif spec.file == "game/client/foundry_import/mod.rs" then
            ctx.layout.contains(ctx.layout.source(ctx, "game/main.rs"),
                '#[cfg(feature = "client")]\nmod client;', "game/main.rs")
            local client = "game/client/mod.rs"
            ctx.layout.contains(ctx.layout.source(ctx, client),
                '#[cfg(all(\n    test,\n    not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))\n))]\nmod foundry_import;', client)
        elseif spec.file == "game/runtime/supervisor.rs" then
            local runtime = "game/runtime/mod.rs"
            ctx.layout.contains(ctx.layout.source(ctx, runtime),
                '#[cfg(feature = "server")]\npub mod supervisor;', runtime)
        elseif spec.file == contact_startup then
            roles = {"client", "server"}
            contact_presenter_controls(ctx, source)
        end
        for _, role in ipairs(roles) do
            local cases, problem = rust.declarations(case_source(ctx, spec.file, source, role), spec)
            if not cases then raise("%s", problem) end
            local expected = ctx.inventory[spec.inventory]
            if spec.unit_tests then
                local prefix = spec.module .. "::"
                expected = {}
                for _, name in ipairs(ctx.inventory.UnitTests[spec.inventory]) do
                    if name:sub(1, #prefix) == prefix then table.insert(expected, name) end
                end
            end
            if spec.file == contact_startup and role == "client" then
                local typed = spec.module .. "::" .. presenter_test
                ctx.layout.same({typed}, ctx.inventory[presenter_inventory], presenter_inventory)
                expected = ctx.registry.copy(expected)
                table.insert(expected, typed)
            end
            if spec.additional_inventory then
                expected = ctx.registry.copy(expected)
                table.join2(expected, ctx.inventory[spec.additional_inventory])
            end
            ctx.layout.same(expected, cases, spec.file .. (role and " (" .. role .. ")" or ""))
        end
        prefixes[spec.inventory] = spec.module .. "::"
        if spec.additional_inventory then
            prefixes[spec.additional_inventory] = spec.module .. "::"
            table.insert(wanted, spec.additional_inventory .. "=" .. spec.module)
        end
        if spec.module:match("^server::") or runtime_server_inventories[spec.inventory] then
            table.insert(wanted, spec.inventory .. "=" .. spec.module)
        end
    end
    local registry = ctx.data.read(path.join(ctx.root, "tools/tests/server-groups.json"))
    local selectors = import("core.server_selection", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
    local groups = selectors.inventory(ctx.root) -- enforces order, uniqueness, counts and SHA-256 pins
    if registry.schema ~= 1 or #registry.groups ~= 13 then raise("Expected 13 server selectors") end
    for _, group in ipairs(registry.groups) do
        local expected, body = parts[group.name], groups[group.name]
        if not expected or not body or #group.parts ~= #expected then raise("Invalid selector %s", group.name) end
        local index = 0
        for i, part in ipairs(group.parts) do
            if part.key ~= expected[i] or part.prefix ~= prefixes[part.key] then
                raise("Unexpected inventory for %s part %d", group.name, i)
            end
            local module = assert(part.prefix:match("^([%w_:]+)::$"), "Invalid server selector prefix")
            if module:match("^server::") or runtime_server_inventories[part.key] then
                table.insert(selected, part.key .. "=" .. module)
            end
            for _, name in ipairs(ctx.inventory[part.key]) do
                if not name:match("^" .. part.prefix .. "[%w_]+$") then raise("Wrong-scope test %s", name) end
                index = index + 1
                if body[index] ~= name then raise("Unexpected test at %s position %d", group.name, index) end
            end
        end
        if index ~= #body then raise("Unexpected test count for %s", group.name) end
    end
    ctx.layout.same(wanted, selected, "server selector")
    local single = registry.groups[1]
    local expected = {subject="workspace/test-server/" .. single.name, selector=single.name,
                      groups={[single.name]=groups[single.name]}, filters=groups[single.name]}
    local receipt = {subject=expected.subject, result="pass", exitCode=0,
        focused={groups=ctx.registry.copy(expected.groups), selectors={single.name}, selected=single.count, caseSha256=single.sha256,
                 outputExceeded=false}, counts={selected=single.count, passed=single.count}}
    local opts = {rootdir=path.join(ctx.root, "tools/pipeline"), anonymous=true}
    local results = import("core.test_results", opts)
    results.confirm(ctx, expected, receipt)
    -- Each refusal names its own reason, so a crash inside the check cannot pass.
    local function refused_with(reason, check, value)
        local failure
        try {function() check(value) end, catch {function(err) failure = tostring(err) end}}
        assert(failure and failure:find(reason, 1, true), failure or ("Accepted evidence: " .. reason))
    end
    local function refused(reason, change)
        local altered = ctx.registry.copy(receipt)
        change(altered)
        refused_with(reason, function(value) results.confirm(ctx, expected, value) end, altered)
    end
    refused("Missing server group receipts", function(r) r.focused.groups = nil end)
    refused("Missing ordered server selectors", function(r) r.focused.selectors = nil end)
    refused("Unexpected server selector at 1", function(r) r.focused.selectors[1] = "other" end)
    refused("Unexpected server selector count", function(r) table.insert(r.focused.selectors, single.name) end)
    refused("Server group differs at ", function(r) r.focused.groups[single.name][1] = "another::case" end)
    refused("Conflicting native test status skipped", function(r) r.counts.skipped = 1 end)
    refused("Conflicting native test status failed", function(r) r.counts.failed = 1 end)
    refused("Incomplete native test receipt", function(r) r.success = false end)
    refused("The server receipt differs", function(r) r.subject = "workspace/test-server/focused" end)
    local files = import("domains.build.files", opts)
    local output = path.join(ctx.root, ".data", "build")
    local target = "x86_64-pc-windows-gnullvm"
    local packages = {
        {"test-worker", "wreckshop-worker", {"cli", "wreckshop_worker"}},
        {"test-world", "wreckshop-world", {"world", "wreckshop_world"}},
    }
    for index, package in ipairs(packages) do
        local command, name, binaries = package[1], package[2], package[3]
        local other = packages[3 - index]
        local request = {root=ctx.root, host="windows", command=command, offline=true,
                         package_target={triple=target, output=output}}
        local cases = {}
        for _, binary in ipairs(binaries) do
            for _, case in ipairs(ctx.inventory.UnitTests[binary]) do
                table.insert(cases, binary .. ": " .. case)
            end
        end
        table.sort(cases)
        local package_receipt = {subject="workspace/" .. command, command={"xmake","ws",command,"--offline"},
            platform=target, offline=true, result="pass", exitCode=0, cargoExitCode=0, cases=cases,
            cargoCommand={"cargo","test","--locked","--offline","--target",target,"--target-dir",output,"-p",name},
            build={role=command,target=target}, caseSha256=files.digest(table.concat(cases,"\n")),
            counts={expected=#cases,executed=#cases,passed=#cases}}
        results.confirm(request, nil, package_receipt)
        local function refuse_package(reason, change)
            local altered = ctx.registry.copy(package_receipt)
            change(altered)
            refused_with(reason, function(value) results.confirm(request, nil, value) end, altered)
        end
        -- Missing Cargo exit, then a failed one behind a passing wrapper.
        refuse_package("Incomplete package test receipt", function(r) r.cargoExitCode = nil end)
        refuse_package("Incomplete package test receipt", function(r) r.cargoExitCode = 101 end)
        refuse_package("Package test command differs at argument 10", function(r) r.cargoCommand[10] = other[2] end)
        refuse_package("Package launcher argument differs at 3", function(r) r.command[3] = other[1] end)
        -- A foreign case with a matching digest.
        refuse_package("Incomplete package test receipt", function(r)
            r.cases[1] = "foreign: case"
            r.caseSha256 = files.digest(table.concat(r.cases,"\n"))
        end)
    end
    local cargo = import("domains.verification.discovery.cargo", opts)
    local count = 0
    for _, rows in pairs(cargo.names(ctx.inventory, ctx.host, false)) do count = count + #rows end
    local full = {result="pass", subject="workspace/test", offline=true, exitCode=0,
                  counts={expected=count, executed=count, passed=count}, skipped={}}
    results.workspace(ctx, full)
    local function incomplete(reason, value)
        refused_with(reason, function(evidence) results.workspace(ctx, evidence) end, value)
    end
    incomplete("Incomplete native test receipt", true)
    incomplete("Incomplete workspace test receipt", receipt)
    full.skipped = {{what="synthetic"}}
    incomplete("Conflicting native test status skipped", full)
    full.skipped, full.counts.passed = {}, count-1
    incomplete("Incomplete workspace test receipt", full)
    local incomplete = {}
    for _, gap in ipairs(selectors.gaps(ctx.root)) do
        table.insert(incomplete, gap.name .. " (" .. #gap.filters .. " missing, first " .. gap.filters[1] .. ")")
    end
    assert(#incomplete == 0, "Incomplete native server registrations: " .. table.concat(incomplete, ", "))
    return true
end
