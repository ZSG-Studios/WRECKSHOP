function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    local dir = box.checkout(ctx, work_dir)
    box.selectors(dir)
    box.unknown(ctx, dir, "movement-nope")
    box.unknown(ctx, dir, "addons/rust/movement")
    return true
end
