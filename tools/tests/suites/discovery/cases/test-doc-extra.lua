function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    spec.extra = "   Doc-tests wreckshop_world\nrunning 1 test\ntest game/shared/world/src/lib.rs - f (line 3) ... ok\n" ..
                 "test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out\n"
    launch.require_failure(spec, "results: unexpected case doc:wreckshop_world: game/shared/world/src/lib.rs - f (line 3)")
    return true
end
