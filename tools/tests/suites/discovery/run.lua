-- Discovery runs only on private fixture data. All checks retain their original IDs.
function run(ctx)
    assert(ctx.offline == true, "discovery requires offline mode")
    for key in pairs(ctx.inputs) do raise("unexpected discovery input %s", key) end
    local base = path.join(ctx.root, "tools/pipeline")
    local runner = import("core.runner", {rootdir = base, anonymous = true})
    local registry = import("core.registry", {rootdir = base, anonymous = true})
    local fixture = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local declared = registry.read(ctx.suite_dir)
    local expected = fixture.find(fixture.load(ctx).Suites, "discovery")
    assert(expected.State == "current" and expected.Runner == "script", "inactive discovery inventory")
    local ids, files = {}, {}
    for _, row in ipairs(declared.cases) do
        assert(row.file == "cases/" .. row.id .. ".lua", "wrong discovery file for " .. row.id)
        table.insert(ids, row.id)
    end
    for _, file in ipairs(os.files(path.join(ctx.suite_dir, "cases", "*.lua"))) do
        table.insert(files, path.basename(file))
    end
    fixture.expect(fixture.compare(expected.Cases, ids), {})
    fixture.expect(fixture.compare(expected.Cases, files), {})
    return runner.run_cases(ctx, function(row, source, work)
        assert(row.file == "cases/" .. row.id .. ".lua", "unexpected discovery case path")
        local case = import(row.id, {rootdir = path.directory(source), anonymous = true, nocache = true})
        assert(type(case.check) == "function", "no check in " .. source)
        return case.check(ctx, row, work)
    end)
end
