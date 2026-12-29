-- One shared admission, cancellation and partial-receipt path for every gameplay suite.
function run(ctx, name, domain, expected)
    local core = path.join(ctx.root, "tools/pipeline/core")
    local runner = import("runner", {rootdir=core, anonymous=true})
    local data = import("data", {rootdir=core, anonymous=true})
    assert(ctx.name == name and ctx.offline == true, name .. " requires offline selection")
    assert(ctx.scope == "case" or ctx.scope == "suite", name .. " invalid selection scope")
    assert(#ctx.cases == (ctx.scope == "case" and 1 or expected), name .. " incomplete selection")
    local root = path.join(ctx.root, "tools/pipeline/domains/gameplay")
    local engine = import(domain .. ".checks", {rootdir=root, anonymous=true})
    local host = import("gameplay", {rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host),anonymous=true})
    local native = name=="gameplay-simulator" or name=="gameplay-rejoin" or name=="gameplay-replacement"
    for key in pairs(ctx.inputs) do
        assert(native and host.tool_input(key), "unexpected gameplay input " .. tostring(key))
    end
    local seen = {}
    return runner.run_cases(ctx, function(row, file, work)
        assert(not seen[row.id] and row.file == "cases/" .. row.id .. ".json", "wrong source or repeated gameplay case")
        seen[row.id] = true
        local initial = hash.sha256(file)
        local spec = data.read(file)
        -- The original path identifies the pre-migration case in Git. Only the
        -- selected JSON file is read and hashed for this run.
        local original = "tools/tests/suites/" .. name .. "/cases/" .. row.id .. ".ps1"
        assert(spec.id == row.id and spec.source == original, "case identity or original source differs")
        data.write(path.join(work, "gameplay-input.json"), {
            suite=name, scope=ctx.scope, id=row.id, file=row.file, sha256=initial, original=original,
            native_source=spec.native_source, host=ctx.host, target=ctx.target, host_arch=ctx.host_arch,
            target_arch=ctx.target_arch, kind="offline-fixture"
        })
        assert(engine.check(ctx, row, spec, work) == true, "missing checked outcome")
        assert(hash.sha256(file) == initial and ctx.cancelled() == false, "changed or cancelled case")
        return true
    end)
end
