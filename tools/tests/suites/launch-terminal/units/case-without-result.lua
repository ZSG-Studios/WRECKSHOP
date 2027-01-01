-- WS-259: the real suite runner names the source of a case that returns nothing.
local samples = {
    {id="none", source="units/none.lua", check=function() end,
     refusal="case returned no value [units/none.lua]"},
    {id="nil", check=function() return nil end,
     refusal="case returned no value [cases/nil.json]"},
    {id="extra", check=function() return true, true end,
     refusal="case returned more than one value [cases/extra.json]"},
    {id="false", check=function() return false end,
     refusal="no positive case result"},
    {id="pass", check=function() return true end}
}

function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local suite = import("tools.pipeline.domains.launch.suite", opts)
    local registry = import("tools.pipeline.core.registry", opts)
    local data = import("tools.pipeline.core.data", opts)
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local dir = path.join(work, "s")
    assert(not os.exists(dir) and not os.islink(dir), "Expected a fresh suite fixture")
    os.mkdir(path.join(dir, "cases"))
    io.writefile(path.join(dir, "run.lua"), "-- The unit calls the suite runner itself.\n")
    local rows = data.array()
    for _, sample in ipairs(samples) do
        local file = "cases/" .. sample.id .. ".json"
        data.write(path.join(dir, file), {id=sample.id})
        table.insert(rows, {id=sample.id, file=file, native_source=sample.source})
    end
    data.write(path.join(dir, "suite.json"), {schema=1, name="s", coordinator="run.lua", cases=rows})

    for i, sample in ipairs(samples) do
        local calls = 0
        local out = path.join(work, sample.id)
        os.mkdir(out)
        local nested = {root=ctx.root, suite_dir=dir, name="s", scope="case", offline=true, inputs={},
                        cases=data.array({registry.copy(rows[i])}), work_dir=out, run_id="fixture",
                        cancelled=function() return false end}
        local ok, outcome = pcall(suite.run, nested, #samples, function()
            calls = calls + 1
            return sample.check()
        end)
        local saved = data.read(path.join(out, sample.id, "verification.json"))
        assert(calls == 1 and saved.id == sample.id, "The runner did not reach fixture " .. sample.id)
        if sample.refusal then
            assert(not ok and saved.result == "fail", "The runner accepted fixture " .. sample.id)
            assert(tostring(outcome):find(sample.refusal, 1, true),
                   "Wrong refusal for " .. sample.id .. ": " .. tostring(outcome))
        else
            assert(ok and outcome.result == "pass" and #outcome.cases == 1 and saved.result == "pass",
                   "The runner refused a passing fixture: " .. tostring(outcome))
        end
    end
    return true
end
