function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local dir, before, watched = evidence.guests(ctx, work_dir)
    local file = path.join(dir, "addons/rust/movement/shared/src/addon.rs")
    f.write(file, io.readfile(file) .. "// changed")
    return f.expect(evidence.states(ctx, dir, before, watched), {
        "addons/c/movement: current", "addons/rust/movement: stale: addons/rust/movement/shared/src/addon.rs", "experiences: current"
    })
end
