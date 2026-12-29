-- The source check consumes existing evidence. Only the full built run produces a closure.
function run(ctx)
    local bridge = import("tools.pipeline.domains.build.consumers_bridge", {rootdir=ctx.root, anonymous=true})
    if ctx.command == "consumers" then return bridge.action(ctx, "consumers", "audit", {}) end
    assert(ctx.command == "consumers-built", "unknown consumer command")
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local history = import("tools.pipeline.domains.build.history", {rootdir=ctx.root, anonymous=true})
    local subject = "workspace/consumers-built"
    local claim = history.claim(ctx, {subject}, (ctx.inputs or {}).label)
    local suite_dir = path.join(ctx.root, "tools/tests/suites/build-consumers-built")
    local selected = data.read(path.join(suite_dir, "suite.json"))
    local work = path.join(ctx.root, ".data/testing", subject, claim.run)
    assert(not os.exists(work), "run directory in use")
    os.mkdir(work)
    local task = {root=ctx.root, name=selected.name, suite_dir=suite_dir, scope="suite",
                  cases=selected.cases, work_dir=work, host=ctx.host, target=ctx.target,
                  host_arch=ctx.host_arch, target_arch=ctx.target_arch, inputs={}, offline=ctx.offline,
                  consumer_helper=ctx.consumer_helper, cancelled=ctx.cancelled or function() return false end}
    local start, result, failure
    try {
        function()
            start = bridge.action(ctx, "consumers", "begin", claim)
            result = bridge.checks(task)
        end,
        catch {function(err) failure = tostring(err) end}
    }
    local closed = bridge.action(ctx, "consumers", "finish", {run=claim.run, startedAt=claim.startedAt,
                                 fingerprint=start and start.fingerprint, checks=result and result.cases, error=failure})
    if not task.cancelled() then history.retain(ctx, {subject}, claim.run, (ctx.inputs or {}).keep) end
    if failure then raise("%s", failure) end
    assert(closed.result == "pass", "consumer evidence could not be closed")
    return closed
end
