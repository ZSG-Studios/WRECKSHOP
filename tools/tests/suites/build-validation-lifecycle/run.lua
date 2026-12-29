-- Each descriptor selects one bounded behavior in the build domain.
function run(ctx)
    assert(ctx.name == "build-validation-lifecycle" and ctx.offline, "expected the offline build-validation-lifecycle suite")
    local domain = import("tools.pipeline.domains.build.lifecycle", {rootdir = ctx.root})
    return domain.verify(ctx)
end
