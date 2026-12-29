-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "trial-server", 8,
        "8C1E704EA04B5FFF967013A904A3784EE0494DDEB161636F12197BB116C7FD35")
end
