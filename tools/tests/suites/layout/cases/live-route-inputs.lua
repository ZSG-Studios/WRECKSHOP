function check(ctx, row, work_dir)
    -- Authored scenarios, plans, route decisions, receipts and closure evidence.
    for _, file in ipairs({
        "gameplay/plan/stock.json", "gameplay/plan/display.json", "gameplay/compare/checkpoints.json",
        "gameplay/plan/settings.lua", "gameplay/plan/materialize.lua",
        "gameplay/plan/checks.lua", "gameplay/plan/receipt.json", "gameplay/plan/pins.json",
        "gameplay/trial/common.lua", "gameplay/trial/disk.lua", "gameplay/trial/ledger.lua",
        "gameplay/trial/pair.lua", "gameplay/trial/projection.lua", "gameplay/trial/finish.lua",
        "launch/trial_session.lua", "launch/trial_baselines.lua", "launch/trial_routing.lua",
        "launch/trial_authority.lua", "launch/trial_closure.lua", "launch/status.lua", "launch/process.lua",
        "launch/session.lua", "launch/capture.lua", "launch/pins.lua", "build/private_files.lua",
        "daybreak/launch.lua", "daybreak/plan.lua", "daybreak/outcomes.lua", "daybreak/connection.lua",
        "daybreak/observations.lua", "daybreak/frames.lua", "daybreak/barrier_evidence.lua",
        "daybreak/full.lua", "daybreak/full_io.lua", "daybreak/native/src/full_data.rs",
        "daybreak/protocol.lua", "daybreak/rejoin.lua", "daybreak/session_order.lua",
        "daybreak/worker_completion.lua", "daybreak/native/Cargo.toml", "daybreak/native/Cargo.lock",
        "daybreak/native/src/main.rs", "daybreak/native/src/macos.rs"
    }) do
        local owner = "tools/pipeline/domains/" .. file
        ctx.layout.source(ctx, owner)
        if file:match("%.json$") then ctx.data.read(path.join(ctx.root, owner)) end
    end
    -- Read the provider's fixed module imports as text. Never invoke a live adapter.
    for _, file in ipairs(os.files(path.join(ctx.root,"tools/pipeline/domains/daybreak/*.lua"))) do
        local source = ctx.layout.source(ctx, path.relative(file,ctx.root))
        for name in source:gmatch('import%s*%(%s*"tools%.pipeline%.domains%.daybreak%.([%w_]+)"') do
            ctx.layout.source(ctx, "tools/pipeline/domains/daybreak/" .. name .. ".lua")
        end
    end
    for _, file in ipairs({
        "scenarios/first-playable.psd1", "scenarios/plan.ps1", "scenarios/input.ps1",
        "session/trial-anchor.ps1", "session/trial-application-plan.ps1", "session/retained-trial-plan.ps1",
        "trial-mismatch-release.ps1", "session/trial-selection.ps1", "session/trial-handoff.ps1",
        "session/managed-trial-observers.ps1", "session/trial-public-finish.ps1", "session/trial-launcher-closure.ps1"
    }) do
        local adapter = "tools/live/" .. file
        if os.isfile(path.join(ctx.root, adapter)) then ctx.layout.source(ctx, adapter) end
    end
    return true
end
