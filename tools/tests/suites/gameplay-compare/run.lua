function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    return runner.run(ctx, "gameplay-compare", "compare", 23, {["unrecorded-subject"]="cases/unrecorded-subject.lua"})
end
