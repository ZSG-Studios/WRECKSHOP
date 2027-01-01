-- The source path in a case is provenance only. The selected operation is data.
function check(ctx, row, spec, work)
    local root = path.join(ctx.root, "tools/pipeline/domains/gameplay")
    local opt = {rootdir = root, anonymous = true}
    local h = import("trial.common", opt)
    assert(ctx.name == "gameplay-trial-" .. spec.family and spec.id == row.id,
           "trial inventory and case disagree")
    local prefix = spec.leg .. "-"
    local op = spec.id:sub(1, #prefix) == prefix and spec.id:sub(#prefix + 1) or spec.id
    assert(spec.operation == op and (spec.leg == "zero" or spec.leg == "impaired")
           and spec.anchor == (spec.leg == "zero" and 1000 or 2000), "wrong trial or anchor")
    local parts = {common = h, json = import("core.base.json", {anonymous = true}),
                   data = import("data", {rootdir=path.join(ctx.root,"tools/pipeline/core"), anonymous=true}),
                   finish = import("trial.finish", opt)}
    local actual
    if spec.family == "baselines" or spec.family == "retained" then
        if spec.family == "baselines" then
            parts.closed = import("trial.closed", opt)
            parts.evidence = import("trial.evidence", opt)
        end
        actual = parts.finish.run(parts, spec)
    else
        parts.projection = import("trial.projection", opt)
        parts.ledger = import("trial.ledger", opt)
        if spec.family == "joint" or spec.family == "occurrences" or
           (spec.family == "terminal" and op:sub(1,9) ~= "terminal-") then
            actual = parts.ledger.run(parts, spec)
        else
            assert(spec.family == "pair" or spec.family == "sources" or spec.family == "terminal",
                   "unknown gameplay trial family")
            parts.disk = import("trial.disk", opt)
            parts.pair = import("trial.pair", opt)
            if spec.family == "pair" then
                -- Challenge the real comparator on copies of the pinned fixture.
                -- Keep the two original legs intact for the positive comparison.
                local compare = parts.pair.compare
                local pcall = import("lib.lua.pcall", {anonymous=true})
                parts.pair = {compare=function(p, docs, selection)
                    local manifest = docs.Manifest
                    for _,field in ipairs({"Run","Session","AuthorityCapture"}) do
                        local zero = h.clone(manifest.zero, {[field]=manifest.impaired[field]})
                        local changed = h.clone(docs, {Manifest=h.clone(manifest, {zero=zero})})
                        local ok, err = pcall(function() compare(p, changed, selection) end)
                        assert(not ok and tostring(err):find("require two independently bound gameplay legs",1,true),
                               "missing paired gameplay refusal for shared " .. field)
                    end
                    return compare(p, docs, selection)
                end}
            end
            actual = parts.disk.run(parts, ctx.root, spec, work)
        end
    end
    assert(type(actual) == "string" and actual == spec.expected,
           "expected [" .. tostring(spec.expected) .. "], observed [" .. tostring(actual) .. "]")
    return true
end
