function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local matrix = abi.guests(ctx, work_dir, {id="movement-cpp", edit=function(output) table.remove(output, 1) end})
    return abi.refuses(function() abi.verify(ctx, matrix) end, "ABI guest printed 0 case lists")
end
