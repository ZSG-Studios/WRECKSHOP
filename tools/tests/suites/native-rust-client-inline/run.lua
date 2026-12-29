-- Pin id, exact filter, declaration source, physical source hold and host gate in inventory order.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    -- Keep the original 34 rows pinned independently of the six shared Windows selectors.
    return rust.run(ctx, "client-inline", 40,
        "FFE5AB9FDFA77FB96A4B5D1031FB278ADA3B7DD7554B6E1ABD2868D23DD61C7F",
        {count=6,digest="CC07B562BE4E3A079EE3B4DA072D5007963063EDFA191322B15083B94BDE1A97"})
end
