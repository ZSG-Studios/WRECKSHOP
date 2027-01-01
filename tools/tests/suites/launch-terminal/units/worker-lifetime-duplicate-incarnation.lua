function check(ctx)
    local support=import("worker_lifetime_support",{rootdir=ctx.suite_dir,anonymous=true})
    return support.check(ctx,"worker-lifetime-duplicate-incarnation")
end
