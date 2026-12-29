function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    sample.edit(spec, "test tests::accepts_an_empty_wasm_module ... ok", "test tests::accepts_an_empty_wasm_module - should panic ... ok")
    launch.require_pass(spec)
    return true
end
