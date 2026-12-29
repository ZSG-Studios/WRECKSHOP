-- Offline readers selected by core/launch.lua. Never starts a client, server or GPU session.
function run(ctx, flags, subject)
    local runner = import("runner", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    assert(type(subject) == "string" and subject:match("%S"), "Missing original rendering evidence")
    local frame = ctx.command == "live-frames"
    assert(frame or ctx.command == "live-performance", "Unexpected rendering command")
    local args = {"--" .. ctx.command, ctx.work_dir, path.absolute(subject, ctx.root)}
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
    local code = os.execv(exe, args, {curdir=ctx.root, try=true})
    local receipt = path.join(ctx.work_dir, "evidence.json")
    if code ~= 0 or not os.isfile(receipt) then
        ctx.launch_failure = ctx.command .. " evidence incomplete or failed"
        raise("%s", ctx.launch_failure)
    end
    ctx.launch_record.evidenceSha256 = hash.sha256(receipt):upper()
    ctx.launch_record.phase = "rendering-reviewed"
    return true
end
