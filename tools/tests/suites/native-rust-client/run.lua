-- Pin the ordered id=filter=source lines for the entire suite, including focused runs.
function run(ctx)
    local rust = import("rust", {rootdir = path.join(ctx.root, "tools/pipeline/domains/backlog"), anonymous = true})
    return rust.run(ctx, "client", 33,
        "E263A74E85E25EBD7766396B5C99E3E1E2A96D8BA451A48C2D349E55AAEA0D97")
end
