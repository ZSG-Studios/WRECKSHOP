-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "worker-trace", 5,
        "8227F36337B9363F53548BE25B2E3D357F08F16C7E6ADB7D3AE602919D42070C")
end
