-- Keep ownership independent of server-groups.json. Re-pinning two swapped
-- groups must not silently change which tests a focused selector requests.
local parts = {
    timing = {"ServerSessionUnitTests", "ServerSimulationUnitTests",
              "WindowsServerFirstFenceTimingUnitTests", "WindowsServerFirstFenceSolveProbeUnitTests"},
    presentation = {"ServerSessionPresentationUnitTests", "ServerAuthorityPresentationUnitTests",
                    "ServerLivePresentationUnitTests", "WindowsContactDenialStartupUnitTests",
                    "SharedPeerWireUnitTests", "WindowsSharedScriptLoadWireUnitTests"},
    ["protocol-diagnostics"] = {"ServerProtocolDiagnosticUnitTests"},
    ["control-files"] = {"ServerControlFileUnitTests"},
    lifecycle = {"WindowsServerControlFileLifecycleUnitTests"},
    ["restoration-job"] = {"WindowsServerRestorationJobUnitTests"},
    ["restoration-stop"] = {"WindowsServerRestorationStopUnitTests"},
    ["restoration-adapter"] = {"WindowsServerRestorationAdapterUnitTests"},
    ["adapter-timing"] = {"WindowsServerAdapterTimingUnitTests"},
    ["peer-timing"] = {"WindowsServerPeerTimingUnitTests"},
    ["native-timing"] = {"WindowsServerNativeTimingUnitTests"},
    ["applied-input"] = {"ServerAuthorityUnitTests"}
}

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
            if file == "game/runtime/launch/contact_denial_startup.rs" then
                local server = relative:match("^cases/contact_denial_startup/server%-") ~= nil
                local expected_role = server and "server" or "client"
                local gate = server and '#[cfg(all(feature = "server", not(feature = "client")))]'
                    or '#[cfg(any(feature = "client", not(feature = "server")))]'
                local name = assert(body:match("#%[test%]%s+fn%s+(contact_denial_[%w_]+)%s*%("),
                                    "Expected a ContactDenial test in " .. relative)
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
                    ctx.layout.contains(body, '#[test]\n#[should_panic(expected = "H11 requires a positive whole second")]', relative)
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
    local wanted, selected, prefixes = {}, {}, {}
    for _, spec in ipairs(rust.sources()) do
        local source = ctx.layout.source(ctx, spec.file)
        local roles = {false}
        if spec.file == "game/shared/diagnostics/wire.rs" then
            check_roles(ctx, source)
            roles = {"client", "server"}
        elseif spec.file == "game/runtime/launch/contact_denial_startup.rs" then
            roles = {"client", "server"}
        end
        for _, role in ipairs(roles) do
            local cases, problem = rust.declarations(case_source(ctx, spec.file, source, role), spec)
            if not cases then raise("%s", problem) end
            ctx.layout.same(ctx.inventory[spec.inventory], cases, spec.file .. (role and " (" .. role .. ")" or ""))
        end
        prefixes[spec.inventory] = spec.module .. "::"
        if spec.module:match("^server::") then
            table.insert(wanted, spec.inventory .. "=" .. spec.module)
        end
    end
    local registry = ctx.data.read(path.join(ctx.root, "tools/tests/server-groups.json"))
    local selectors = import("core.server_selection", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
    local groups = selectors.inventory(ctx.root) -- enforces order, uniqueness, counts and SHA-256 pins
    if registry.schema ~= 1 or #registry.groups ~= 12 then raise("Expected 12 server selectors") end
    for _, group in ipairs(registry.groups) do
        local expected, body = parts[group.name], groups[group.name]
        if not expected or not body or #group.parts ~= #expected then raise("Invalid selector %s", group.name) end
        local index = 0
        for i, part in ipairs(group.parts) do
            if part.key ~= expected[i] or part.prefix ~= prefixes[part.key] then
                raise("Unexpected inventory for %s part %d", group.name, i)
            end
            local module = assert(part.prefix:match("^([%w_:]+)::$"), "Invalid server selector prefix")
            if module:match("^server::") then table.insert(selected, part.key .. "=" .. module) end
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
    local function refused(change)
        local altered = ctx.registry.copy(receipt)
        change(altered)
        local rejected = false
        try {function() results.confirm(ctx, expected, altered) end, catch {function() rejected=true end}}
        assert(rejected, "Mixed or incomplete server evidence was accepted")
    end
    refused(function(r) r.focused.groups = nil end)
    refused(function(r) r.focused.selectors = nil end)
    refused(function(r) r.focused.selectors[1] = "other" end)
    refused(function(r) table.insert(r.focused.selectors, single.name) end)
    refused(function(r) r.focused.groups[single.name][1] = "another::case" end)
    refused(function(r) r.counts.skipped = 1 end)
    refused(function(r) r.counts.failed = 1 end)
    refused(function(r) r.success = false end)
    refused(function(r) r.subject = "workspace/test-server/focused" end)
    local cargo = import("domains.verification.discovery.cargo", opts)
    local count = 0
    for _, rows in pairs(cargo.names(ctx.inventory, ctx.host, false)) do count = count + #rows end
    local full = {result="pass", subject="workspace/test", offline=true, exitCode=0,
                  counts={expected=count, executed=count, passed=count}, skipped={}}
    results.workspace(ctx, full)
    local function incomplete(value)
        local rejected = false
        try {function() results.workspace(ctx, value) end, catch {function() rejected=true end}}
        assert(rejected, "Incomplete native workspace evidence was accepted")
    end
    incomplete(true)
    incomplete(receipt)
    full.skipped = {{what="synthetic"}}
    incomplete(full)
    full.skipped, full.counts.passed = {}, count-1
    incomplete(full)
    local incomplete = {}
    for _, gap in ipairs(selectors.gaps(ctx.root)) do
        table.insert(incomplete, gap.name .. " (" .. #gap.filters .. " missing, first " .. gap.filters[1] .. ")")
    end
    assert(#incomplete == 0, "Incomplete native server registrations: " .. table.concat(incomplete, ", "))
    return true
end
