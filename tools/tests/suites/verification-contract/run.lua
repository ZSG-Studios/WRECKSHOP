-- This coordinator performs each case through runner.run_cases.
function resume_cases()
    return true
end

-- The master selects cases. Fixtures use real registry, coordinator and batch APIs.
function run(ctx)
    local pipeline = path.join(ctx.root, "tools", "pipeline")
    import("core.runner", {rootdir = pipeline, alias = "runner"})
    import("core.registry", {rootdir = pipeline, alias = "registry"})
    import("core.data", {rootdir = pipeline, alias = "data"})
    if not data.is_object(ctx.inputs) then
        raise("verification-contract takes no external inputs.")
    end
    for _ in pairs(ctx.inputs) do raise("verification-contract takes no external inputs.") end
    local manifest = registry.read(ctx.suite_dir)
    local expected
    for _, suite in ipairs(data.read(path.join(ctx.root, "tools", "tests", "expected.json")).Suites) do
        if suite.Id == "verification-contract" then
            if expected or suite.State ~= "current" then raise("Ambiguous or inactive verification inventory") end
            expected = suite.Cases
        end
    end
    if ctx.name ~= "verification-contract" or manifest.name ~= ctx.name or not data.is_array(expected) or
       #manifest.cases ~= #expected then raise("Incomplete verification contract inventory") end
    for i, row in ipairs(manifest.cases) do
        if row.id ~= expected[i] or row.file ~= "cases/" .. row.id .. ".json" then
            raise("Registration differs at " .. row.id)
        end
    end
    import("domains.verification.contract_fixtures", {rootdir = pipeline, alias = "fixtures"})
    import("domains.verification.contract_registry", {rootdir = pipeline, alias = "registration"})
    import("domains.verification.contract_dispatch", {rootdir = pipeline, alias = "dispatch"})
    import("domains.verification.contract_batch", {rootdir = pipeline, alias = "batch"})
    import("domains.verification.contract_rust", {rootdir = pipeline, alias = "rust"})
    import("domains.verification.contract_resume", {rootdir = pipeline, alias = "resume"})
    local modules = {runner = runner, registry = registry, data = data, fixtures = fixtures}
    local checks = {
        nested = registration.nested, manifest = registration.manifest,
        selection = registration.selection, verdict = registration.verdict,
        coverage = registration.coverage, unused = registration.unused,
        dispatch = dispatch.check, coordinator = dispatch.coordinator,
        batch = batch.check, inputs = batch.inputs, offline = batch.offline, rust = rust.check,
        paired_trial_inputs = batch.paired_trial_inputs, native_result = batch.native_result,
        resume = resume.check, lost_manifest = fixtures.lost_manifest
    }
    return runner.run_cases(ctx, function(row, source, directory)
        local spec = data.read(source)
        if type(spec) ~= "table" or spec.id ~= row.id or not checks[spec.check] then
            raise("Unknown or mismatched verification contract: " .. row.id)
        end
        local fixture = fixtures.context(ctx, directory, modules)
        checks[spec.check](fixture, spec)
        return true
    end)
end
