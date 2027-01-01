-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "trial-server", 9,
        "CDED08323980CB5E5BB49BFFE02C4B9D32FF8D622D2A6412D97330C30F2C7C45")
end
