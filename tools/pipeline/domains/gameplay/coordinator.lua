-- One shared admission, cancellation and partial-receipt path for every gameplay suite.
local variant_controls = {
    ["crash-exit-at-cutoff"] = true,
    ["crash-exit-after-cutoff"] = true,
    ["clean-exit-nonzero"] = true,
    ["retirement-wrong-peer"] = true,
    ["retirement-wrong-player"] = true
}

function run(ctx, name, domain, expected, dedicated_sources)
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
        -- Historical selectors retain the original case path. New reader
        -- controls identify the implementation that actually runs them.
        local suite = "tools/tests/suites/" .. name .. "/"
        local unit = dedicated_sources and dedicated_sources[row.id]
        local original = suite .. (unit or ("cases/" .. row.id .. ".ps1"))
        if unit then assert(spec.native_source == original, "Dedicated case source differs") end
        if name=="gameplay-rejoin" and spec.mode=="reader-contract" then
            original = "tools/pipeline/domains/gameplay/session/review_controls.lua"
        elseif name=="gameplay-variants" and variant_controls[row.id] then
            original = "tools/pipeline/domains/gameplay/session/variants.lua"
        end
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
