local inventory = {
    "missing-executable-path", "missing-command-line", "missing-path-and-command", "omitted-path",
    "omitted-command", "inventory-failed", "inventory-partial", "inventory-null",
    "nontext-executable-path", "native-prefix", "native-command", "project-xmake-image",
    "project-game-command", "project-worker-image", "shell-forward", "shell-backslash",
    "shell-mixed-case", "conflict-then-incomplete", "first-incomplete", "later-conflict",
    "self-excluded", "name-excluded", "shell-root-only", "shell-script-only",
    "outside-native", "complete-empty", "text-completion", "blank-path",
    "blank-command", "nontext-command", "mistyped-self", "omitted-map-fields", "incompatible-client-image"
}

function run(ctx)
    local suite = import("tools.pipeline.domains.launch.suite", {rootdir=ctx.root, anonymous=true})
    local adapter = "tools/workflow/process-preflight.lua"
    local function identity()
        local file = path.join(ctx.root,adapter)
        assert(os.isfile(file) and not os.islink(file),"Missing process preflight adapter")
        return hash.sha256(file):upper()
    end
    local original = identity()
    local preflight = import("tools.workflow.process-preflight", {rootdir=ctx.root, anonymous=true,nocache=true})
    local registry = import("tools.pipeline.core.registry", {rootdir=ctx.root, anonymous=true})
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local json = import("core.base.json", {anonymous=true})
    local maps = import("tools.pipeline.domains.launch.maps", {rootdir=ctx.root, anonymous=true})
    assert(ctx.name == "launch-preflight" and maps.empty(ctx.inputs), "preflight uses only synthetic inventories")
    local manifest = registry.read(ctx.suite_dir)
    for i, id in ipairs(inventory) do
        local row = manifest.cases[i]
        assert(row and row.id == id and row.file == "cases/" .. id .. ".json", "preflight inventory differs at " .. id)
    end
    local function decide(input, reason)
        local response = table.pack(preflight.run({root=ctx.root, inputs=input}))
        assert(response.n == 1 and data.is_object(response[1]), "expected one preflight decision")
        local result = response[1]
        local clear = reason == "none"
        local expected = {phase="process-preflight", status=clear and "process-check-clear" or "blocked-before-tests",
                          reason=reason, testOutcome="not-run", selected=0, executed=0, passed=0}
        for key, value in pairs(expected) do assert(result[key] == value, "wrong " .. key) end
        for key in pairs(result) do assert(expected[key] ~= nil, "unexpected inventory metadata") end
        local advances = result.status == "process-check-clear" and result.reason == "none"
        assert(advances == clear, "incorrect admission route")
        if not advances then
            assert(result.phase ~= "test" and result.testOutcome ~= "failed" and result.executed == 0, "workload misclassification")
        end
        return result
    end
    local blocked = 0
    local report = suite.run(ctx, 33, function (_, row, spec, work)
        assert(identity() == original,"Process preflight adapter changed before dispatch")
        data.write(path.join(work,"adapter.json"),{path=adapter,sha256=original})
        local result = decide(spec.input, spec.expected)
        if row.id == "missing-executable-path" or row.id == "missing-command-line" or
           row.id == "missing-path-and-command" then
            local input = registry.copy(spec.input)
            if row.id ~= "missing-command-line" then input.Rows[1].ExecutablePath = json.purenull end
            if row.id ~= "missing-executable-path" then input.Rows[1].CommandLine = json.purenull end
            decide(input,spec.expected)
        elseif row.id == "project-worker-image" then
            local input = registry.copy(spec.input)
            local helper = input.Rows[1]
            helper.Name = "Wreckshop-Private-Files.EXE"
            decide(input,"conflict") -- project-owned executable
            helper.ExecutablePath = "OUTSIDE-PRIVATE"
            helper.CommandLine = "COMMAND-PRIVATE " .. input.ProjectRoot
            decide(input,"conflict") -- project-owned command
            helper.CommandLine = "COMMAND-PRIVATE"
            decide(input,"none")
            helper.ExecutablePath = nil
            decide(input,"missing-ExecutablePath")
            helper.CommandLine = json.purenull
            decide(input,"missing-both")
            helper.ExecutablePath = "OUTSIDE-PRIVATE"
            decide(input,"missing-CommandLine")
            helper.ProcessId = input.CurrentProcessId
            decide(input,"none")
        elseif row.id == "complete-empty" then
            assert(data.is_array(spec.input.Rows) and #spec.input.Rows == 0 and spec.expected == "none")
            local invalid = spec.invalidRows
            assert(data.is_array(invalid) and #invalid == 2 and invalid[1] == json.purenull
                   and data.is_object(invalid[2]) and maps.empty(invalid[2]), "expected null and empty-object controls")
            for _, rows in ipairs(invalid) do
                local input = registry.copy(spec.input)
                input.Rows = rows
                decide(input, "inventory-error")
            end
        end
        assert(identity() == original,"Process preflight adapter changed during dispatch")
        if result.status == "blocked-before-tests" then blocked = blocked + 1 end
        return result
    end)
    if ctx.scope == "suite" then assert(blocked == 27, "expected 27 refusals and 6 clear decisions") end
    return report
end
