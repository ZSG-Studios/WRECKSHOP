-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "client", 39,
        "3C8937F80B5B3088179E8138DF1F3C6E8D4206875D9C2D8BBDD3320395C7299B")
end
