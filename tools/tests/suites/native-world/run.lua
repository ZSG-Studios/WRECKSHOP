-- The master owns selection, run identity and cancellation.
function run(ctx)
    local domain = path.join(ctx.root, "tools/pipeline/domains/backlog")
    local options = {rootdir=domain,anonymous=true}
    return import("refusal",options).run(ctx,import("world",options).run,domain)
end
