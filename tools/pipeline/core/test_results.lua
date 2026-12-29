-- Workspace and grouped Cargo receipts have different scopes. An exit-only
-- package command cannot satisfy either receipt contract.
local here = os.scriptdir()
local data = import("data", {rootdir=here, anonymous=true})

local function receipt(result)
    assert(data.is_object(result) and result.result == "pass" and result.exitCode == 0 and
           result.error == nil and (result.success == nil or result.success == true) and
           data.is_object(result.counts), "Incomplete native test receipt")
    for _, key in ipairs({"failed","ignored","blocked","cancelled","diagnostic","incomplete","unstarted","skipped"}) do
        local value = result[key]
        assert((value == nil or value == false or value == 0 or
                (key == "skipped" and type(value) == "table" and table.empty(value))) and
               (result.counts[key] == nil or result.counts[key] == 0), "Conflicting native test status " .. key)
    end
end

function workspace(ctx, result)
    receipt(result)
    local inventory = data.read(path.join(ctx.root,"tools/tests/expected.json"))
    local cargo = import("tools.pipeline.domains.verification.discovery.cargo", {rootdir=ctx.root, anonymous=true})
    local expected = 0
    for _, rows in pairs(cargo.names(inventory, ctx.host, false)) do expected = expected + #rows end
    assert(result.subject == "workspace/test" and result.offline == true and expected > 0 and
           result.counts.expected == expected and result.counts.executed == expected and
           result.counts.passed == expected, "Incomplete workspace test receipt")
end

function confirm(ctx, selection, result)
    if selection then
        receipt(result)
        import("server_selection", {rootdir=here, anonymous=true}).confirm(selection, result)
    elseif ctx.command == "test" then
        workspace(ctx, result)
    else
        assert((ctx.command == "test-worker" or ctx.command == "test-world" or ctx.command == "test-server") and
               not ctx.subject and ctx.offline == true, "Unexpected package test request")
        receipt(result)
        local inventory = data.read(path.join(ctx.root,"tools/tests/expected.json"))
        local package_tests = import("tools.pipeline.domains.build.workspace", {rootdir=ctx.root, anonymous=true})
        local names = package_tests.package_case_names(ctx, inventory)
        local files = import("tools.pipeline.domains.build.files", {rootdir=ctx.root, anonymous=true})
        local subject = ctx.command == "test-server" and "workspace/test-server-ungrouped" or "workspace/" .. ctx.command
        assert(result.subject == subject and result.offline == true and
               data.is_array(result.command) and result.command[1] == "xmake" and
               result.command[2] == "ws" and result.command[3] == ctx.command and
               data.is_array(result.cargoCommand) and result.cargoCommand[1] == "cargo" and
               result.cargoCommand[2] == "test" and result.cargoCommand[3] == "--locked" and
               result.cargoCommand[4] == "--offline" and
               data.is_array(result.cases) and #result.cases == #names and #names > 0 and
               result.caseSha256 == files.digest(table.concat(names, "\n")) and
               result.counts.expected == #names and result.counts.executed == #names and
               result.counts.passed == #names, "Incomplete package test receipt")
        for index, name in ipairs(names) do
            assert(result.cases[index] == name, "Package test receipt differs at " .. name)
        end
    end
end
