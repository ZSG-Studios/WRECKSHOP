-- Offline fixtures only. The rollback source string is provenance, never a file to execute.
local runs = {}
local modules = {
    ["gameplay-impairment"] = "impairment",
    ["gameplay-observations"] = "observations",
    ["gameplay-simulator"] = "simulator"
}

function check(ctx, row, spec, work)
    local name = modules[ctx.name]
    assert(name and name == spec.domain and row.id == spec.id and ctx.offline == true, "wrong simulation case")
    local root = path.join(ctx.root, "tools/pipeline/domains/gameplay/simulation")
    local data = import("data", {rootdir = path.join(ctx.root, "tools/pipeline/core"), anonymous = true})
    local common = import("support", {rootdir = root, anonymous = true})
    local owner = import(name, {rootdir = root, anonymous = true})
    local file = path.join(ctx.suite_dir, row.file)
    local before = common.digest(file)
    runs[ctx] = runs[ctx] or {}
    local evidence = owner.exercise(ctx, spec, work, data, common, root, runs[ctx])
    if row.id == ctx.cases[#ctx.cases].id then runs[ctx] = nil end
    assert(evidence and not ctx.cancelled(), "missing simulation evidence or cancelled")
    assert(before == common.digest(file), "simulation case changed during observation")
    evidence.caseId, evidence.caseSha256 = row.id, before
    data.write(path.join(work, "simulation.json"), evidence)
    return true
end
