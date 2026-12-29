function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    return box.refused(ctx, work_dir, "world", "native-world", 35, "game/platform/world")
end
