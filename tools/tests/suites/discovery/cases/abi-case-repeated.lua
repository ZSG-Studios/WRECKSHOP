function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    return abi.wire(ctx, work_dir, "movement-zig", " V8 ", " V8 V8 ", "duplicate case V8")
end
