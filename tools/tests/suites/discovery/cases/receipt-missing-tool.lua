function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    spec.version = "missing: stub has no tool"
    local receipt = launch.require_failure(spec, "build.compiler")
    assert(receipt.build.compiler == spec.version, "missing version was obscured")
    return true
end
