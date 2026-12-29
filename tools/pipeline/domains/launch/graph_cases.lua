local pcall = import("lib.lua.pcall", {anonymous = true})

local function refused(reason, operation)
    local ok, message = pcall(operation)
    if ok or not tostring(message):find(reason, 1, true) then
        raise("Expected refusal '%s', observed %s", reason, ok and "success" or tostring(message))
    end
end

local function fixture(root)
    local server = {
        "0wreckshop v0.1.0 (" .. root .. "/game)|server",
        "1bevy v0.1.0 (" .. root .. "/engine/bevy)|bevy_log,bevy_state,multi_threaded,std",
        "2bevy_window v0.1.0 (" .. root .. "/engine/bevy/crates/bevy_window)|",
        "3wgpu-types v1.0.0|",
        "1bevy_rapier2d v0.1.0 (" .. root .. "/engine/rapier/bindings/bevy_rapier/bevy_rapier2d)|dim2",
        "2bevy_window v0.1.0 (" .. root .. "/engine/bevy/crates/bevy_window)| (*)",
        "1bevy_rapier3d v0.1.0 (" .. root .. "/engine/rapier/bindings/bevy_rapier/bevy_rapier3d)|dim3",
        "1lightyear v0.1.0 (" .. root .. "/engine/lightyear/crates/core/lightyear)|interpolation,netcode,prediction,replication,server,std,udp",
        "2bevy_replicon v0.1.0 (" .. root .. "/engine/bevy_replicon)|client,server"
    }
    local client = {}
    for i, line in ipairs(server) do
        client[i] = line:gsub("|server$", "|client"):gsub(",server,std,", ",client,std,")
    end
    table.insert(client, "1bevy_render v0.1.0 (" .. root .. "/engine/bevy/crates/bevy_render)|")
    return server, client
end

local function with_macro(root, server, line, full)
    local rows = {
        server[1], server[2],
        "2bevy_internal v0.20.1+wreckshop (" .. root .. "/engine/bevy/crates/bevy_internal)|",
        "3bevy_app v0.20.1+wreckshop (" .. root .. "/engine/bevy/crates/bevy_app)|",
        line
    }
    if full then
        table.insert(rows, "1serde v1.0.230|derive")
        table.insert(rows, "2serde_derive v1.0.230 (proc-macro)|")
    end
    for i = 3, #server do table.insert(rows, server[i]) end
    return rows
end

function check(ctx, row, spec, case_dir)
    local graph = import("tools.pipeline.domains.launch.graph", {rootdir = ctx.root, anonymous = true})
    local root, id = ctx.root, row.id
    local server, client = fixture(root)
    local function analyze() return graph.analyze(root, server, client) end
    local derive = path.join(root, "engine/bevy/crates/bevy_derive")
    if id == "graphs-and-type-only-origins" then
        local proof = analyze()
        assert(#spec.origins == 2)
        for _, expected in ipairs(spec.origins) do
            local found = false
            for _, origin in ipairs(proof.type_only) do if origin == expected then found = true end end
            assert(found, "Missing dependency origin %s", expected)
        end
        assert(#proof.client_control == 1 and proof.client_control[1] == spec.client_control)
    elseif id == "proc-macro-rows-and-origins" then
        server = with_macro(root, server, "4bevy_derive v0.20.1+wreckshop (proc-macro) (" .. derive .. ")|", true)
        local by_name = {}
        for _, package in ipairs(analyze().server) do by_name[package.name] = package end
        local a, b = by_name[spec.local_macro], by_name[spec.registry_macro]
        assert(a.path == derive and a.version == spec.local_version and a.parent.name == spec.local_parent)
        assert(not b.path and b.version == spec.registry_version and b.parent.name == spec.registry_parent)
        assert(#a.features == 0 and #b.features == 0)
    elseif id == "proc-macro-malformed-row" or id == "proc-macro-vendored-origin-refused" then
        local malformed = id == "proc-macro-malformed-row"
        assert(#spec.rows == (malformed and 3 or 2))
        for _, text in ipairs(spec.rows) do
            local line = text:gsub("{derive}", function() return derive end):gsub("{root}", function() return root end)
            local rows = with_macro(root, server, line, false)
            refused(spec.refuse, function()
                if malformed then graph.parse(rows) else graph.analyze(root, rows, client) end
            end)
        end
    elseif id == "empty-graph" then
        refused(spec.refuse, function() graph.parse({}) end)
    elseif id == "truncated-depth" then
        local lines = {server[spec.depths[1] + 1], server[spec.depths[2] + 1]}
        refused(spec.refuse, function() graph.parse(lines) end)
    elseif id == "forbidden-closure" then
        assert(#spec.packages == 8)
        for _, name in ipairs(spec.packages) do
            table.insert(server, "3" .. name .. " v0.1.0|")
            refused(string.format(spec.refuse, name), analyze)
            table.remove(server)
        end
    elseif id == "client-control-missing" then
        table.remove(client)
        refused(spec.refuse, analyze)
    elseif id == "registry-bevy-refused" then
        server[2] = spec.row
        refused(spec.refuse, analyze)
    elseif id == "opposite-role-refused" then
        server[1] = server[1]:gsub("|server$", "|" .. spec.features)
        refused(spec.refuse, analyze)
    elseif id == "missing-protocol-feature" then
        server[8] = server[8]:gsub("," .. spec.feature .. ",", ",")
        refused(spec.refuse, analyze)
    elseif id == "protocol-match" then
        graph.protocol(spec.server, spec.client)
    elseif id == "protocol-mismatch" or id == "protocol-missing" then
        refused(spec.refuse, function() graph.protocol(spec.server, spec.client) end)
    else
        raise("Unknown graph behavior %s", id)
    end
    return true
end
