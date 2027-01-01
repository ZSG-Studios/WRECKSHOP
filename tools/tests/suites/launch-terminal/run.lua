function run(ctx)
    local opts = {rootdir=ctx.root,anonymous=true}
    local maps = import("tools.pipeline.domains.launch.maps",opts)
    assert(ctx.name == "launch-terminal" and maps.empty(ctx.inputs), "launch-terminal takes no external inputs")
    local suite = import("tools.pipeline.domains.launch.suite",opts)
    local checks = import("tools.pipeline.domains.launch.terminal_checks",opts)
    local adapters = import("tools.pipeline.domains.launch.role_checks",opts)
    return suite.run(ctx,67,function(ctx,row,spec,work)
        if row.id == "rejoin-owner-sequence" or row.id == "trial-baseline-admission-wait"
            or row.id == "moving-owner-send-window" or row.id == "h11-recovery-tail-wait"
            or row.id == "h11-startup-selection" or row.id == "session-provider-failure-keeps-code"
            or row.id == "launch-failure-keeps-code" or row.id == "early-movement-same-name" or row.id == "control-hold-window" or row.id == "case-without-result"
            or row.id == "rejoin-window-hold" or row.id == "early-ticket" then
            assert(spec.check == row.id and
                   row.native_source == "tools/tests/suites/launch-terminal/units/" .. row.id .. ".lua",
                   "Unexpected rejoin case source")
            return import("units." .. row.id,{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,work)
        end
        if row.id == "worker-interruption-closed-evidence" then
            assert(spec.check == row.id and row.native_source == "tools/tests/suites/launch-terminal/units/worker-interruption-closed-evidence.lua",
                   "Unexpected worker interruption case source")
            return import("units.worker-interruption-closed-evidence",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,work)
        end
        if row.id == "full-b-publication-readiness" then
            assert(spec.check == row.id and
                   row.native_source == "tools/tests/suites/launch-terminal/units/full-b-publication-readiness.lua",
                   "Unexpected Full publication case source")
            return import("units.full-b-publication-readiness",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,work)
        end
        if row.id:match("^session%-adapter%-") then
            return adapters.check_adapter(ctx,row,spec,work)
        end
        if spec.check == "worker-lifetime" then
            local source = "tools/tests/suites/launch-terminal/units/" .. row.id .. ".lua"
            assert((row.id:match("^worker%-lifetime%-") or row.id == "steady-mode-table") and row.native_source == source,
                   "Unexpected worker lifetime case source")
            return import("units." .. row.id,{rootdir=ctx.suite_dir,anonymous=true}).check(ctx)
        end
        return checks.check(ctx,row,spec,work)
    end)
end
