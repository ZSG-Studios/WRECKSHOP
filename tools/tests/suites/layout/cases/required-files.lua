function check(ctx, row, work_dir)
    local files = ctx.inventory.Files
    if #files == 0 then raise("Missing required source inventory") end
    for _, file in ipairs(files) do
        ctx.layout.source(ctx, file)
    end
    return true
end
