function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    return runner.run(ctx, "gameplay-movement", "session", 16, {
        ["early-movement-executed-bytes"]="units/early-movement-executed-bytes.lua"
    })
end
