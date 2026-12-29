function check(ctx, row, work_dir)
    local l = ctx.layout
    l.contains(l.source(ctx, "xmake.lua"), '{nil, "incompatible-sha256", "kv", nil,', "xmake.lua")
    local options = l.command_options(ctx)
    local key, digest = "incompatible-sha256", string.rep("aB", 32)
    local flags = {mode="Protocol", ["connection-hooks"]="hooks", ["pins-file"]="pins"}
    l.refused(options, "live-session", flags, "scenario", "Missing or inapplicable --" .. key)
    for _, invalid in ipairs({digest:sub(2), digest .. "A", "Z" .. digest:sub(2)}) do
        flags[key] = invalid
        l.refused(options, "live-session", flags, "scenario", "Expected 64 hexadecimal digits")
    end
    flags[key], flags.mode = digest, "Full"
    l.refused(options, "live-session", flags, "scenario", "Missing or inapplicable --" .. key)
    l.refused(options, "live-frames", {[key]=digest}, "review", "Unexpected --" .. key)
    flags.mode = "Protocol"
    options.check_live("live-session", flags, "scenario")
    local count = 0
    for _, arg in ipairs(options.argv(flags, "scenario")) do
        if arg == "--" .. key .. "=" .. digest:upper() then count = count + 1 end
    end
    if count ~= 1 then raise("Expected one normalized incompatible client digest in the live arguments") end
    l.contains(l.dispatch(ctx), '"build-incompatible-client"', "core.commands")
    local routing = "tools/pipeline/domains/launch/trial_routing.lua"
    l.contains(l.source(ctx, routing), '"client/wreckshop-client-incompatible" .. suffix', routing)
    l.pattern("\n" .. l.source(ctx, "game/Cargo.toml"), '\ntest%-incompatible%-client%s*=%s*%["client"%]', "game/Cargo.toml")
    return true
end
