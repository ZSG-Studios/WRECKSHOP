function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    return abi.wire(ctx, work_dir, "movement-luau", " R35", " R35 R36", "unexpected case R36")
end
