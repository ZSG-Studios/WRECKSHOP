-- Pin the ordered id=filter=source=split=windows_only rows even in a focused run.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "worker-check", 76,
        "32DF8F1C49D8ACD42A3CE1596A7B8B7025677C1411BF28EA40596FD69A27DFC8")
end
