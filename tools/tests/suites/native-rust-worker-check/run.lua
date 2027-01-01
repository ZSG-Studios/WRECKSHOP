-- Pin the ordered id=filter=source=split=windows_only rows even in a focused run.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "worker-check", 80,
        "FA8F3ABA18A6E84D331B1DA671BFA423E0CBA3D299884724C27AC638FDD88EF7")
end
