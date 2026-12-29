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

function check(ctx, row, work_dir)
    local rust = import("domains.verification.layout_rust", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
    rust.controls()
    local wanted, selected, prefixes = {}, {}, {}
    for _, spec in ipairs(rust.sources()) do
        local cases, problem = rust.declarations(ctx.layout.source(ctx, spec.file), spec)
        if not cases then raise("%s", problem) end
        ctx.layout.same(ctx.inventory[spec.inventory], cases, spec.file)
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
    if os.isfile(path.join(ctx.root, "tools/wreckshop.ps1")) then
        local launcher = ctx.layout.source(ctx, "tools/wreckshop.ps1")
        local legacy = assert(launcher:match("\n    %$serverGroups = %[ordered%]@{\n(.-)\n    }\n"),
                              "Missing compatibility selector table")
        local compatibility = {}
        for key, module in legacy:gmatch("([%w_]+)%s*=%s*'(server::[%w_:]+)::'") do
            table.insert(compatibility, key .. "=" .. module)
        end
        ctx.layout.same(wanted, compatibility, "Windows compatibility selector")
    end
    return true
end
