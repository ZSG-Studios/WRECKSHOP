function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    spec.version = "missing: control"
    local receipt = launch.require_failure(spec, "Receipt lacks a required field: build.compiler")
    assert(receipt.exitCode == 1, "failed receipt recorded success")
    return true
end
