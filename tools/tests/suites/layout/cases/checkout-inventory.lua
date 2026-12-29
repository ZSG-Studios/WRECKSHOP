-- Use exactly the readers exercised by discovery's independently selected negative controls.
function check(ctx, row, work_dir)
    local root = ctx.root
    local imports = {rootdir = path.join(root, "tools/pipeline"), anonymous = true}
    local records = import("domains.verification.discovery.inventory", imports)
    local metadata = import("domains.verification.discovery.metadata", imports)
    local problems = {}
    local checks = {records.packages, metadata.commands, records.qualification, metadata.pins}
    for _, compare in ipairs(checks) do
        for _, finding in ipairs(compare(root, ctx.inventory)) do table.insert(problems, finding) end
    end
    if ctx.cancelled() then raise("Layout cancelled before Cargo metadata") end
    for _, finding in ipairs(metadata.members(ctx, root, ctx.inventory)) do table.insert(problems, finding) end
    if #problems > 0 then raise("Checkout differs from expected.json:\n%s", table.concat(problems, "\n")) end
    return true
end
