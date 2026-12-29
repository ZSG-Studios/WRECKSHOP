function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    launch.require_pass(spec)
    assert(spec.catalog_called, "missing --catalog invocation")
    return true
end
