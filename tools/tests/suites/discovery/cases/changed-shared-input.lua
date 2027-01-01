function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local dir, before, watched = evidence.guests(ctx, work_dir)
    local file = path.join(dir, "sdk/abi/abi.h")
    f.write(file, io.readfile(file) .. "// changed")
    return f.expect(evidence.states(ctx, dir, before, watched), {
        "addons/c/movement: stale: sdk/abi/abi.h", "addons/rust/movement: stale: sdk/abi/abi.h", "experiences: current"
    })
end
