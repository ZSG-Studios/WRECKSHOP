-- Synthetic scheduling observations. The shared runner owns cancellation,
-- isolated case directories, partial receipts and exact result attribution.
function run(ctx)
    local base = path.join(ctx.root, "tools", "pipeline")
    local registry = import("core.registry", {rootdir = base, anonymous = true})
    local runner = import("core.runner", {rootdir = base, anonymous = true})
    local domain = import("domains.scheduling.queue_handoff", {rootdir = base, anonymous = true})
    local declared = registry.read(ctx.suite_dir)
    if ctx.name ~= "workflow-scheduling" or declared.name ~= ctx.name or #declared.cases ~= 109 then
        raise("workflow-scheduling requires the 109 registered cases in suite.json")
    end
    local full = ctx.scope == "suite"
    if (not full and ctx.scope ~= "case") or #ctx.cases ~= (full and 109 or 1) then
        raise("Incomplete workflow-scheduling selection for %s", tostring(ctx.scope))
    end
    local expected = {}
    for _, row in ipairs(declared.cases) do
        if row.file ~= "cases/" .. row.id .. ".lua" then
            raise("Unexpected workflow-scheduling/%s source [%s]", row.id, row.file)
        end
        expected[row.id] = row.file
    end
    for index, row in ipairs(ctx.cases) do
        if not expected[row.id] or expected[row.id] ~= row.file or (full and row.id ~= declared.cases[index].id) then
            raise("Invalid workflow-scheduling/%s selection [%s]", tostring(row.id), tostring(row.file))
        end
    end
    local api = domain.create(ctx.root)
    local function fixture(name)
        local file = path.join(ctx.suite_dir, name .. ".lua")
        if not name:match("^[a-z_]+$") or not os.isfile(file) or os.islink(file) then
            raise("Invalid scheduling fixture %s", name)
        end
        return import(name, {rootdir = ctx.suite_dir, anonymous = true})
    end
    local common = fixture("fixtures")
    return runner.run_cases(ctx, function(row, source, case_dir)
        local case = import("cases." .. row.id, {rootdir = ctx.suite_dir, anonymous = true})
        if type(case.run) ~= "function" then raise("Missing scheduling check in %s", source) end
        return case.run(common.create(api, fixture), case_dir)
    end)
end
