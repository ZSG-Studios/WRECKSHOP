function run(ctx)
    local modules = {rootdir = ctx.root, anonymous = true}
    local suite = import("tools.pipeline.domains.launch.suite", modules)
    local startup = import("tools.pipeline.domains.launch.startup", modules)
    local check, finish = startup.prepare(ctx)
    local result = suite.run(ctx, 40, check)
    finish()
    if ctx.scope == "suite" then
        assert(result.result == "pass" and #result.cases == 40, "incomplete startup result")
        print("Startup verified: " .. #result.cases .. " of 40 cases.")
    end
    return result
end
