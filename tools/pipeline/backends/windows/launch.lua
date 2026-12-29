-- Host bindings. Target roles are never executed by a cross host.
function startup()
    return {lifetime=true, normal=2, extra=4, leftover=4, grandchild=6, names={"conhost","wreckshop-launch"}}
end

function graphical_session()
    return true
end

function fixture_inputs()
    return {external_linker=false, apple_sdk=false}
end

function canonical(value)
    return value:lower()
end

function trial_rust()
    return true
end

function configure(ctx, e)
    e.role_root = path.join(e.output, "live")
    e.envs.TEMP, e.envs.TMP = e.temp, e.temp
    e.envs.CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER = e.linker
end
