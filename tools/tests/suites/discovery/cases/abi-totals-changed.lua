function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local function damaged(name, edit, reason)
        local matrix = abi.guests(ctx, path.join(work_dir, name), {id="movement-odin", edit=edit})
        abi.refuses(function() abi.verify(ctx, matrix) end, reason)
    end
    damaged("duplicate", function(output) table.insert(output, output[2]) end, "ABI guest needs exactly one recovery summary")
    damaged("terminal", function(output) table.remove(output) end, "ABI guest lacks one terminal worker pass")
    damaged("changed", function(output) output[2] = "16 accepted, 35 refused, 34 recovered" end, "ABI guest recovery differs")
    return true
end
