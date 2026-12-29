function check(ctx, row, work_dir)
    local l = ctx.layout
    l.pattern(l.source(ctx, "game/runtime/mod.rs"), '#%[path%s*=%s*"addon%-host/mod%.rs"%]', "game/runtime/mod.rs")
    l.contains(l.dispatch(ctx), '["check-addon"]', "core.commands")
    local guests = "tools/pipeline/domains/backlog/guests.lua"
    local worker = l.source(ctx, guests)
    l.pattern(worker, 'tools%.checked%(ctx,%s*"cargo",%s*{%s*"build".-"%-p",%s*"wreckshop%-worker"', guests)
    l.contains(worker, "game/runtime/addon-worker/src/main.rs", guests)
    l.contains(worker, '"sdk"', guests)
    local managed = "tools/pipeline/domains/backlog/managed.lua"
    l.pattern(l.source(ctx, managed), 'run%("dotnet",%s*{%s*"build",[^}]*"%-p:IncludeSourceRevisionInInformationalVersion=false"', managed)
    return true
end
