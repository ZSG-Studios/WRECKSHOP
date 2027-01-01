-- Pin the ordered id=filter=source=split=windows_only rows even in a focused run.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "worker-cli", 3,
        "00E1763FDF7B6CA86B8901A1863FF74E77F0255F4A58D1457B004CDD9848E456")
end
