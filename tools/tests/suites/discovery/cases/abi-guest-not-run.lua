function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local matrix = abi.guests(ctx, work_dir, {omit="movement-c3"})
    return abi.refuses(function() abi.verify(ctx, matrix) end, "missing case movement-c3")
end
