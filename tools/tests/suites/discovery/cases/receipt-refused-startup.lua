function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    return box.refused(ctx, work_dir, "startup", "launch-startup", 40, "experiences/blank/startup")
end
