function check(ctx, row, work_dir)
    local files = ctx.inventory.Files
    if #files == 0 then raise("Missing required source inventory") end
    for _, file in ipairs(files) do
        if not (file:match("%.ps1$") or file:match("%.psd1$")) or os.isfile(path.join(ctx.root, file)) then
            ctx.layout.source(ctx, file)
        end
    end
    return true
end
