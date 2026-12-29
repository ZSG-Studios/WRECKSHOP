-- Pin the ordered id=filter=source=source_hold=windows_only rows even in a focused run.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "worker-cli", 1,
        "72E5753A26E21DD9208E05B15411716A818E90AA6F0411E971ED6FA069D7924E")
end
