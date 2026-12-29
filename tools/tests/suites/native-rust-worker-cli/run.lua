-- Pin the ordered id=filter=source=split=windows_only rows even in a focused run.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "worker-cli", 1,
        "7C9D6FC1BC7049800FC066F8AA7A943F65D6BECC4B5452A326DE349AA7D325D6")
end
