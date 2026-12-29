function check(ctx, row, work_dir)
    local root = path.join(ctx.root, "tools/tests/suites")
    local registered = {}
    local suites, pending = ctx.registry.discover(ctx.root)
    for _, item in ipairs(pending or {}) do
        raise("Incomplete suite registration for %s (%s)", item.name, item.reason)
    end
    for _, suite in ipairs(suites) do
        if registered[suite.name] then raise("Duplicate suite %s", suite.name) end
        registered[suite.name] = suite
        local dir = path.join(root, suite.name)
        local files = {}
        for _, item in ipairs(suite.cases) do files[item.file] = true end
        for _, extension in ipairs({"lua", "json"}) do
            for _, file in ipairs(os.files(path.join(dir, "cases/**." .. extension), {hidden = true})) do
                if not files[ctx.layout.relative(file, dir)] then raise("Unregistered case: %s", file) end
            end
        end
    end
    for _, dir in ipairs(os.dirs(path.join(root, "*"))) do
        if not registered[path.filename(dir)] and (os.isfile(path.join(dir, "run.lua")) or os.isdir(path.join(dir, "cases"))) then
            raise("Missing direct suite.json for %s", dir)
        end
    end
    if #ctx.inventory.RequiredSuites == 0 then raise("Empty migrated suite baseline") end
    for name in pairs(ctx.layout.unique(ctx.inventory.RequiredSuites, "required suite")) do
        if not registered[name] then raise("Missing required suite %s", name) end
    end
    for _, name in ipairs({"layout", "discovery", "verification-contract"}) do
        local expected = ctx.layout.current(ctx.inventory.Suites, name)
        local actual = {}
        for _, item in ipairs(registered[name].cases) do table.insert(actual, item.id) end
        ctx.layout.same(expected.Cases, actual, name)
    end
    return true
end
