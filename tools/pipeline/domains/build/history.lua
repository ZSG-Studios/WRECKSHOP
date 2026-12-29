-- Only core.slot may select a different evidence tree. Never derive an
-- alternate root from the caller's inputs or an environment variable alone.
-- claim(ctx, {subject, ...}, label) returns {run, startedAt}. Create a logs
-- or testing mirror at the start of each attempt, including failed attempts.
-- receipt(ctx, record) adds finishedAt and durationSeconds, returning the saved
-- record. Supply run, startedAt, subject, result, integer exitCode, platform
-- (target triple), source, command={"xmake","ws",ctx.command,...}, inputs (flat
-- root-relative "/" path -> SHA256 map from e.files.snapshot), and optional
-- required={"compiler",...} for fields in build. Use retain after publication.
-- Guest success also needs addon="movement-"..language, language, profile,
-- recordSha256 = SHA256 of domains/build/catalog.json, artifactSha256,
-- moduleSha256, build.compiler and build.linker (exact first lines), and
-- source.rustPinSha256 / source.toolPinsSha256 for backend rust.json /
-- packages.json. Include all package files, the catalog, and every build
-- dependency in inputs. Use inputPaths=freshness.guest_inputs(ctx,item) and
-- inputRecordSha256=evidence.record(inventory,addon) to cross-check coverage.
-- Command selectors use --language=ids or the exact
-- movement-<language> subject for check-addon. Never convert a failed receipt
-- to a pass. No caller may reuse a terminal run directory.
local function request(ctx, action, values)
    if ctx.slot or ctx.data_root then
        assert(ctx.slot and ctx.job and ctx.data_root and ctx.slot_driver and ctx.slot_driver.isolated == true
            and ctx.slot_driver.task == "ws-slot" and ctx.cancelled and not ctx.cancelled(),
            "inactive validation history owner")
        assert(action == "claim" or action == "receipt" or action == "retain", "primary history required")
        if action == "receipt" then
            assert((values.validationSlot == nil or values.validationSlot == ctx.slot)
                and (values.validationJob == nil or values.validationJob == ctx.job), "wrong receipt owner")
            values.validationSlot,values.validationJob = ctx.slot,ctx.job
        end
    end
    local bridge = import("tools.pipeline.domains.build.consumers_bridge", {rootdir=ctx.root, anonymous=true})
    return bridge.action(ctx, "history", action, values)
end

function claim(ctx, subjects, label)
    return request(ctx, "claim", {subjects=subjects, label=label or ""})
end

function receipt(ctx, record)
    if ctx.cancelled and ctx.cancelled() then
        record.result,record.exitCode = "interrupted",130
    end
    return request(ctx, "receipt", record)
end

function retain(ctx, subjects, current, keep)
    return request(ctx, "retain", {subjects=subjects, current=current, keep=keep or 5})
end

function run(ctx)
    local action = ctx.command
    if action == "history" then action = (ctx.args or {})[1] or "stale" end
    assert(action == "stale" or action == "claim" or action == "retain" or action == "receipt",
           "unknown history operation")
    return request(ctx, action, ctx.inputs or {})
end
