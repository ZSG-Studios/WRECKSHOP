-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "trial-client", 31,
        "A86FC5E34D9AF83F90E385FC99134A9909373CD524F65AE33F9EBA0976E6DBA8")
end
