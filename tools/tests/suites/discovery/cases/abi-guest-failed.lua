function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local matrix = abi.guests(ctx, work_dir, {id="movement-rust", fail="movement-rust", edit=function(output)
        output[1], output[2], output[3] = "broken", "Error: R7: the guest accepted it", nil
    end})
    local log = io.readfile(path.join(work_dir, "native-logs/worker-rust/stdout.log"))
    assert(log:find("Error: R7: the guest accepted it", 1, true), "lost worker failure detail")
    return abi.refuses(function() abi.verify(ctx, matrix) end, "ABI worker did not complete movement-rust")
end
