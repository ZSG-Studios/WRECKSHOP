function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local stage = import("domains.verification.discovery.stage", {rootdir = base, anonymous = true})
    local all = stage.registrations(ctx, work_dir)
    stage.mutate(ctx, work_dir, "launch-graph", all["launch-graph"], "protocol-missing", "protocol-unexpected")
    stage.mutate(ctx, work_dir, "launch-trial-routing", all["launch-trial-routing"], "zero-route", "wrong-route")
    stage.mutate(ctx, work_dir, "gameplay-variants", all["gameplay-variants"], "observer-reversed-crash-start")
    stage.mutate(ctx, work_dir, "gameplay-rejoin", all["gameplay-rejoin"], "missing-replacement-motion")
    stage.mutate(ctx, work_dir, "launch-fixtures", all["launch-fixtures"], "observations-and-projection-rows")
    return true
end
