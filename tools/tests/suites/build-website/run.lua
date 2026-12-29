-- Each descriptor selects one bounded behavior in the build domain.
function run(ctx)
    assert(ctx.name == "build-website" and ctx.offline, "expected the offline build-website suite")
    local domain = import("tools.pipeline.domains.build.website", {rootdir = ctx.root})
    return domain.verify(ctx)
end
