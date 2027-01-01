function resume_cases()
    return true
end
function run(ctx)
    local modules = {rootdir=ctx.inputs.pipeline, anonymous=true}
    local runner = import("core.runner", modules)
    local data = import("core.data", modules)
    if ctx.inputs.refuse == ctx.name then raise("fixture coordinator denied before a case") end
    return runner.run_cases(ctx, function(row, file)
        local case = data.read(file)
        assert(case.id == row.id and case.suite == ctx.name, "Wrong fixture case identity")
        local trace = ctx.inputs.trace
        local previous = os.isfile(trace) and io.readfile(trace) or ""
        io.writefile(trace, previous .. ctx.name .. "/" .. row.id .. "\n")
        if case.fail then return runner.assertion_failure("fixture case failed: " .. row.id) end
        return true
    end)
end
