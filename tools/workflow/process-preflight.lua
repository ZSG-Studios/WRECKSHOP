-- The caller supplies its actual completed census and retains the admission decision.
function run(ctx)
    local preflight = import("tools.pipeline.domains.launch.preflight", {rootdir=ctx.root, anonymous=true})
    return preflight.decide(ctx.inputs)
end
