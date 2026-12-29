function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    spec.catalog_exit = 3
    local receipt = launch.require_failure(spec, "results: --catalog exited with code 3")
    assert(receipt.error == "results: --catalog exited with code 3", "unexpected catalog diagnostic")
    return true
end
