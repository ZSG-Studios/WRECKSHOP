function check(ctx, row, work_dir)
    -- Authored scenarios, plans, route decisions, receipts and closure evidence.
    for _, file in ipairs({
        "gameplay/plan/stock.json", "gameplay/plan/display.json", "gameplay/compare/checkpoints.json",
        "gameplay/plan/settings.lua", "gameplay/plan/materialize.lua",
        "gameplay/plan/checks.lua", "gameplay/plan/receipt.json", "gameplay/plan/pins.json",
        "gameplay/plan/full.lua", "gameplay/plan/bridge.lua", "gameplay/plan/annotation.json",
        "gameplay/contact/checks.lua", "gameplay/contact/lifecycle.lua", "gameplay/contact/live.lua",
        "gameplay/contact/normalize.lua", "gameplay/contact/order.lua",
        "gameplay/contact/physical.lua", "gameplay/contact/pin.lua",
        "gameplay/contact/plan.lua", "gameplay/contact/presenter.lua", "gameplay/contact/vector.json",
        "gameplay/contact/review.lua",
        "gameplay/session/identity.lua", "gameplay/session/sources.lua",
        "gameplay/session/rejoin_collection.lua", "gameplay/session/rejoin_observer.lua",
        "gameplay/session/rejoin-plans.json", "gameplay/session/crash-rejoin-inside-timeout.json",
        "gameplay/session/denial_receipts.lua", "gameplay/session/denial_workers.lua", "gameplay/session/workers.lua",
        "gameplay/session/viewer_application.lua", "gameplay/session/viewer_contact.lua", "gameplay/session/viewer_review.lua",
        "gameplay/trial/binding.lua", "gameplay/trial/checks.lua", "gameplay/trial/closed.lua",
        "gameplay/trial/evidence.lua", "gameplay/trial/live.lua", "gameplay/trial/workers.lua",
        "launch/contact.lua", "launch/contact_clock.lua", "launch/contact_closure.lua",
        "launch/contact_inputs.lua", "launch/contact_lifetimes.lua",
        "daybreak/contact_startup.lua", "daybreak/contact_originals.lua",
        "daybreak/contact_review.lua", "daybreak/contact_reads.lua",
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
    return true
end
