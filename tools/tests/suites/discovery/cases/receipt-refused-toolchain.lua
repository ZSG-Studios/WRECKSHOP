function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    spec.refused = true
    launch.require_failure(spec, "toolchain refused")
    assert(not spec.asked_version, "asked a refused compiler for its version")
    return true
end
