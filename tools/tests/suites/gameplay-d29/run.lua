function run(ctx)
    local runner = import("coordinator", {rootdir = path.join(ctx.root, "tools/pipeline/domains/gameplay"), anonymous = true})
    local readers = "denial_readers.lua"
    return runner.run(ctx, "gameplay-d29", "plan", 13, {
        ["full-display-input-from-closed-run"] = "cases/full-display-input-from-closed-run.lua",
        ["full-display-input-selected-exercise"] = "cases/full-display-input-selected-exercise.lua",
        ["full-viewer-application-from-closed-run"] = "cases/full-viewer-application-from-closed-run.lua",
        ["addon-denial-refuses-host-cue"] = readers,
        ["addon-denial-refuses-delivered-contact"] = readers,
        ["addon-denial-refuses-early-restoration"] = readers,
        ["full-viewer-contact-refuses-leaked-cue"] = readers,
        ["cue-completion-before-loss"] = "cases/cue-completion-before-loss.lua"
    })
end
