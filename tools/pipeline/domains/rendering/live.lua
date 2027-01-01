-- Offline readers selected by core/launch.lua. Never starts a client, server or GPU session.

-- The operator supplies the binding digest. The evidence owner checks it before
-- and after the analyzer, so never read it from the binding being reviewed.
local function review(ctx, flags, kind)
    local evidence = import("evidence", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    ctx.launch_record.phase = "rendering-review"
    local receipt = evidence.review(ctx, kind, flags["review-input"], flags["review-input-sha256"]:upper())
    ctx.launch_record.reviewInputSha256 = receipt.sourceSha256
    ctx.launch_record.evidenceSha256 = receipt.sha256
    ctx.launch_record.phase = "rendering-reviewed"
    return true
end

function run(ctx, flags, subject)
    if ctx.command == "live-rendering-review" then return review(ctx, flags, subject) end
    local runner = import("runner", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    assert(type(subject) == "string" and subject:match("%S"), "Missing original rendering evidence")
    local frame = ctx.command == "live-frames"
    assert(frame or ctx.command == "live-performance", "Unexpected rendering command")
    local args = {"--" .. ctx.command, ctx.work_dir, path.absolute(subject, ctx.root)}
    -- A directory is a closed Steady run: derive its manifest and grade nothing.
    local derived = not frame and os.isdir(args[3])
    if derived then args[1] = "--steady-manifest" end
    if frame then
        local roles = {Blank=true, A=true, B=true, BClean=true, BCrash=true}
        local role = flags.role or "Blank"
        assert(roles[role], "Invalid launcher role")
        table.insert(args, role)
    end
    ctx.launch_record.phase = "rendering-prepare"
    local exe = runner.analyzer(ctx, ctx.work_dir)
    assert(not ctx.cancelled(), "Cancelled before evidence review")
    ctx.launch_record.phase = "rendering-review"
    local build = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true})
    local code = build.guarded(ctx.host, function()
        local status = os.execv(exe, args, {curdir=ctx.root, try=true})
        return status
    end)
    local receipt = path.join(ctx.work_dir, derived and "timing-manifest.json" or "evidence.json")
    if code ~= 0 or not os.isfile(receipt) then
        ctx.launch_failure = ctx.command .. " evidence incomplete or failed"
        raise("%s", ctx.launch_failure)
    end
    -- A derived manifest is not a verdict, so it takes its own key and phase.
    ctx.launch_record[derived and "manifestSha256" or "evidenceSha256"] = hash.sha256(receipt):upper()
    ctx.launch_record.phase = derived and "rendering-manifest-derived" or "rendering-reviewed"
    return true
end
