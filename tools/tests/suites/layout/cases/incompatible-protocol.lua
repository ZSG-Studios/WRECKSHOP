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
    if os.isfile(path.join(ctx.root, "tools/live/session.ps1")) then
        local session = l.source(ctx, "tools/live/session.ps1")
        l.contains(session, "[ValidatePattern('\\A[0-9A-Fa-f]{64}\\z')][string] $IncompatibleSha256,", "tools/live/session.ps1")
        l.contains(session, "$modeIsProtocol -ne [bool]$IncompatibleSha256", "tools/live/session.ps1")
    end
    if os.isfile(path.join(ctx.root, "tools/wreckshop.ps1")) then
        l.pattern(l.source(ctx, "tools/wreckshop.ps1"), "%$Command%s+%-eq%s+'build%-incompatible%-client'", "tools/wreckshop.ps1")
    end
    if os.isfile(path.join(ctx.root, "tools/live/roles.ps1")) then
        l.contains(l.source(ctx, "tools/live/roles.ps1"), "client/wreckshop-client-incompatible.exe", "tools/live/roles.ps1")
    end
    l.pattern("\n" .. l.source(ctx, "game/Cargo.toml"), '\ntest%-incompatible%-client%s*=%s*%["client"%]', "game/Cargo.toml")
    return true
end
