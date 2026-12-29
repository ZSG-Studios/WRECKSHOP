-- Host bindings. Target roles are never executed by a cross host.
function startup()
    return {lifetime=false, normal=1, extra=2, leftover=2, grandchild=3, names={"wreckshop-launch"}}
end

function graphical_session()
    return false
end

function fixture_inputs()
    return {external_linker=true, apple_sdk=true}
end

function canonical(value)
    return value
end

function trial_rust()
    return false
end

function configure(ctx, e)
    e.role_root = path.join(e.output, "live")
    e.envs.TMPDIR = e.temp
    for _, key in ipairs({"SDKROOT","MACOSX_DEPLOYMENT_TARGET"}) do
        e.envs[key] = e.envs[key] or os.getenv(key)
    end
end
