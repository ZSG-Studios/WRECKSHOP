-- Copied only into the disposable synthetic registry. No external program is run.
local function _visit(root, file, value)
    local trace = path.join(root, file)
    local previous = os.isfile(trace) and io.readfile(trace) or ""
    io.writefile(trace, previous .. value .. "\n")
end

function run(ctx)
    local modules = {rootdir = path.join(ctx.root, "tools", "pipeline"), anonymous = true}
    local runner = import("core.runner", modules)
    local data = import("core.data", modules)
    local root = path.directory(ctx.suite_dir)
    local selector = ctx.name
    if ctx.scope == "case" then selector = selector .. "/" .. ctx.cases[1].id end
    _visit(root, "coordinators.txt", selector)
    if ctx.inputs.expected ~= ctx.name then raise("Wrong synthetic coordinator inputs") end
    if ctx.offline ~= true then raise("Offline execution was lost") end
    if ctx.name == "launch-trial-rust" and ctx.inputs.Offline ~= true then
        raise("The Rust trial coordinator also requires inputs.Offline")
    end
    if ctx.inputs.Offline ~= nil and ctx.inputs.Offline ~= true then raise("Conflicting offline option reached dispatch") end
    local mode = ctx.inputs.mode
    if mode == "fail-beta" and ctx.name == "beta" then raise("Synthetic coordinator refusal") end
    if ctx.inputs.replay and (ctx.inputs.RunId ~= "evidence" or ctx.inputs.Offline ~= nil) then
        raise("Offline was injected into replay evidence")
    end
    local verdict = runner.run_cases(ctx, function(row, file, directory)
        local record = data.read(file)
        if record.id ~= row.id or record.suite ~= ctx.name or not os.isdir(directory) then
            raise("Wrong synthetic case or missing case directory")
        end
        if ctx.inputs.nested then
            if ctx.inputs.token ~= "original" or ctx.inputs.nested.values[1] ~= "original" then
                raise("Reused case inputs")
            end
            ctx.inputs.token = "consumed"
            ctx.inputs.nested.values[1] = "consumed"
        end
        data.write(path.join(directory, "visited.json"), {id = row.id})
        _visit(root, "cases.txt", row.id)
        if mode == "sibling-throws" and row.id == "first" then raise("Unexpected sibling") end
        if row.id == "first" then
            if mode == "throw" or mode == "aggregate" then raise("synthetic refusal") end
            if mode == "false" then return false end
            if mode == "inject" then return {suite = "alpha", result = "pass"} end
            if mode == "nonzero" then return 7 end
            if mode == "diagnostic" then print("PASS fabricated") end
        end
        return true
    end)
    if (mode == "change-current" and ctx.name == "alpha") or
       (mode == "change-prior" and ctx.name == "beta") then
        local file = path.join(root, "alpha", "cases", "first.json")
        io.writefile(file, io.readfile(file) .. " ")
    end
    if mode == "coordinator-missing" then return nil end
    if mode == "coordinator-duplicate" then return verdict, verdict end
    -- Stand in for the Foundry coordinator's own result file.
    if ctx.name == "rendering-foundry" and mode ~= "native-missing" then
        os.mkdir(path.join(ctx.work_dir, "foundry"))
        io.writefile(path.join(ctx.work_dir, "foundry", "result.json"), "{\"result\":\"pass\"}")
    end
    -- Simulate an unsuccessful exit alongside an otherwise valid result.
    if mode == "coordinator-nonzero" then return verdict, 7 end
    return verdict
end
