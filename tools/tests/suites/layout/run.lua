function run(ctx)
    if ctx.name ~= "layout" or type(ctx.inputs) ~= "table" then
        raise("The layout suite takes no external inputs.")
    end
    for key in pairs(ctx.inputs) do raise("Unexpected layout input %s", key) end
    local modules = {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true}
    local data = import("core.data", modules)
    local registry = import("core.registry", modules)
    local runner = import("core.runner", modules)
    local layout = import("domains.verification.layout", modules)
    local inventory = data.read(path.join(ctx.root, "tools/tests/expected.json"))
    local expected = layout.current(inventory.Suites, "layout").Cases
    local manifest = registry.read(ctx.suite_dir)
    if manifest.name ~= "layout" or manifest.coordinator ~= "run.lua" or #manifest.cases ~= #expected then
        raise("Layout registration differs from expected.json.")
    end
    local registered = {}
    for i, entry in ipairs(manifest.cases) do
        if expected[i] ~= entry.id or entry.file ~= "cases/" .. entry.id .. ".lua" then
            raise("Layout registration differs at %s.", entry.id)
        end
        registered[entry.id] = entry.file
    end
    return runner.run_cases(ctx, function(row, source, work_dir)
        if registered[row.id] ~= row.file or source ~= path.join(ctx.suite_dir, row.file) then
            raise("Unknown or mismatched layout case %s.", row.id)
        end
        local case = import("cases." .. row.id, {rootdir = ctx.suite_dir, anonymous = true, nocache = true})
        local context = {}
        for key, value in pairs(ctx) do context[key] = value end
        context.layout, context.inventory = layout, inventory
        context.registry, context.data = registry, data
        return case.check(context, row, work_dir)
    end)
end
