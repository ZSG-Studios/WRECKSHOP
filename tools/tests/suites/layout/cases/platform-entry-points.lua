function check(ctx, row, work_dir)
    local l = ctx.layout
    l.pattern("\n" .. l.source(ctx, "Cargo.toml"), '\nwasmtime%s*=%s*{%s*path%s*=%s*"engine/wasmtime/crates/wasmtime"', "Cargo.toml")
    l.source(ctx, "engine/wasmtime/crates/wasmtime/Cargo.toml")
    l.pattern(l.source(ctx, "game/Cargo.toml"), '%[%[bin%]%]%s*name%s*=%s*"wreckshop"%s*path%s*=%s*"main%.rs"', "game/Cargo.toml")
    local launch = "game/runtime/launch/mod.rs"
    local text = l.source(ctx, launch)
    for _, option in ipairs({"catalog", "startup", "host", "join"}) do
        l.contains(text, '"--' .. option .. '"', launch)
    end
    local pins = "tools/pipeline/domains/launch/pins.lua"
    l.pattern(l.source(ctx, pins), 'local subject%s*=%s*"experiences/movement/multiplayer"', pins)
    local session = "tools/live/session.ps1"
    if os.isfile(path.join(ctx.root, session)) then
        l.pattern(l.source(ctx, session), "%$subject%s*=%s*'experiences/movement/multiplayer'", session)
    end
    return true
end
