function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    return box.refused(ctx, work_dir, "abi", "native-abi", 6, "game/runtime/addon-worker/abi")
end
