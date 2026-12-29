-- Each descriptor selects one bounded behavior in the build domain.
function run(ctx)
    assert(ctx.name == "build-notices" and ctx.offline, "expected the offline build-notices suite")
    local domain = import("tools.pipeline.domains.build.notices", {rootdir = ctx.root})
    return domain.verify(ctx)
end
