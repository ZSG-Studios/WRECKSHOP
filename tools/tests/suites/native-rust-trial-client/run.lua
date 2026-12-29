-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "trial-client", 30,
        "03D0A1955945941BF61AC34DEEDAE281DDF3CB80635C83F2A1211251B69EC7CE")
end
