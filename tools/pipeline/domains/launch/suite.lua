-- Use the master for cancellation, isolation, partial records and failure provenance.
local maps = import("maps", {rootdir = os.scriptdir(), anonymous = true})

function run(ctx, count, check)
    local opts = {rootdir=ctx.root,anonymous=true}
    local runner = import("tools.pipeline.core.runner",opts)
    local registry = import("tools.pipeline.core.registry",opts)
    local data = import("tools.pipeline.core.data",opts)
    local manifest = registry.read(ctx.suite_dir)
    assert(ctx.offline == true and (ctx.scope == "suite" or ctx.scope == "case"), "invalid launch selection")
    assert(manifest.name == ctx.name and #manifest.cases == count, ctx.name .. " inventory differs")
    assert(#ctx.cases == (ctx.scope == "case" and 1 or count), ctx.name .. " incomplete selection")
    local allowed = {}
    for index, row in ipairs(manifest.cases) do allowed[row.id] = index end
    for i, row in ipairs(ctx.cases) do
        local index = allowed[row.id]
        assert(index and (ctx.scope == "case" or index == i) and row.file == manifest.cases[index].file,
               ctx.name .. "/" .. row.id .. " [" .. row.file .. "] unexpected selection")
    end
    return runner.run_cases(ctx,function(row,file,work)
        local spec = data.read(file)
        assert(spec.id == row.id, "case fixture identity differs")
        local response = table.pack(check(ctx,row,spec,work))
        local source = row.native_source or row.file
        assert(response.n > 1 or response[1] ~= nil, "case returned no value [" .. source .. "]")
        assert(response.n == 1, "case returned more than one value [" .. source .. "]")
        local evidence = response[1]
        if runner.is_assertion_failure(evidence) then return evidence end
        if type(evidence) == "table" then
            assert(data.is_object(evidence) and not maps.empty(evidence), "missing case evidence")
            data.write(path.join(work,"launch.json"),evidence)
            assert((evidence.result == nil or evidence.result == "pass") and
                   (evidence.exitCode == nil or evidence.exitCode == 0) and not evidence.failure and not evidence.error and evidence.success ~= false,
                   "case reported failure")
        else
            assert(evidence == true, "no positive case result")
        end
        assert(ctx.cancelled() == false, "cancelled case")
        return true
    end)
end
