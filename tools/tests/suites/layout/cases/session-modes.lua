function check(ctx, row, work_dir)
    local l = ctx.layout
    local options = l.command_options(ctx)
    local modes, declared = ctx.inventory.LiveSessionModes, {}
    local text = l.source(ctx, "tools/pipeline/core/command_options.lua")
    local guard = assert(text:match("local modes%s*=%s*{(.-)}"), "Missing live mode register")
    for mode in guard:gmatch("([%w_]+)%s*=%s*true") do table.insert(declared, mode) end
    l.same(modes, declared, "live mode")
    local digest = string.rep("A", 64)
    for _, mode in ipairs(modes) do
        local flags = {mode=mode, ["connection-hooks"]="hooks", ["pins-file"]="pins"}
        if mode == "Protocol" then flags["incompatible-sha256"] = digest end
        if mode == "ContactDenial" then flags["contact-denial-fixture-sha256"] = digest end
        if mode == "RejoinVariant" then
            flags.variant = "concurrent-same-player"
            flags["variant-registry-file"], flags["variant-registry-sha256"] = "registry", digest
        end
        options.check_live("live-session", flags, "scenario")
    end
    l.refused(options, "live-session", {mode="full", ["connection-hooks"]="hooks", ["pins-file"]="pins"},
              "scenario", "Unsupported live mode")
    local native = "tools/pipeline/domains/rendering/native/src/frames.rs"
    local review = l.source(ctx, native):gsub("%s+", "")
    l.contains(review, 'matches!(role,"A"|"B"|"BClean"|"BCrash")', native)
    l.contains(review, 'role=="Blank"', native)
    local session = "tools/live/session.ps1"
    if os.isfile(path.join(ctx.root, session)) then
        l.contains(l.source(ctx, session), "[ValidateSet('" .. table.concat(modes, "','") .. "')][string] $Mode = 'Full',", session)
    end
    local frames = "tools/tests/multiplayer/frames.ps1"
    if os.isfile(path.join(ctx.root, frames)) then
        l.contains(l.source(ctx, frames), "[ValidateSet('Blank', 'A', 'B', 'BClean', 'BCrash', IgnoreCase = $false)]", frames)
    end
    return true
end
