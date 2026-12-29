-- The registry owns selectors. Never grant credit before the case's evidence exists.
local json = import("core.base.json")

function run(ctx, check)
    assert(#ctx.cases > 0 and (ctx.scope == "suite" or (ctx.scope == "case" and #ctx.cases == 1)), "invalid selection")
    local seen, completed = {}, json.mark_as_array({})
    for _, row in ipairs(ctx.cases) do
        local label = ctx.name .. "/" .. row.id .. " [" .. row.file .. "]"
        assert(not ctx.cancelled(), "cancelled before " .. label)
        assert(not seen[row.id] and row.id:match("^[a-z0-9][a-z0-9%-]*$"), "invalid case " .. label)
        seen[row.id] = true
        local file = path.join(ctx.suite_dir, row.file)
        assert(row.file == "cases/" .. row.id .. ".json" and os.isfile(file) and not os.islink(file), label)
        local work = path.join(ctx.work_dir, row.id)
        assert(not os.exists(work) and not os.islink(work), "case output already exists for " .. label)
        os.mkdir(work)
        local record = {suite = ctx.name, scope = ctx.scope, id = row.id, file = row.file,
                        source_sha256 = hash.sha256(file), startedUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"), result = "incomplete"}
        json.savefile(path.join(work, "started.json"), record)
        local failure
        try {
            function ()
                local spec = import("tools.pipeline.core.data", {rootdir = ctx.root}).read(file)
                local current = table.copy(ctx)
                -- Emit one observation after durable per-case evidence, including for batch harnesses.
                current.on_case = nil
                assert(check(current, row, spec, work) == true, "no passing verdict")
                assert(hash.sha256(file) == record.source_sha256, "case source changed")
                assert(not ctx.cancelled(), "cancelled during case")
            end,
            catch {function (err) failure = tostring(err) end}
        }
        record.result = failure and "fail" or "pass"
        record.finishedUtc = os.date("!%Y-%m-%dT%H:%M:%SZ")
        json.savefile(path.join(work, "result.json"), record)
        if failure then raise("%s %s", label, failure) end
        local item = {id = row.id, file = row.file, result = "pass"}
        table.insert(completed, item)
        if ctx.on_case then ctx.on_case(item) end
    end
    return {suite = ctx.name, scope = ctx.scope, result = "pass", cases = completed}
end
