function check(ctx)
    local support=import("worker_lifetime_support",{rootdir=ctx.suite_dir,anonymous=true})
    assert(support.check(ctx,"worker-lifetime-failed-cleanup")==true,"Missing original worker cleanup refusal")
    local contract=import("tools.pipeline.domains.daybreak.worker_completion_contract",{rootdir=ctx.root,anonymous=true})
    return contract.check(ctx)
end
