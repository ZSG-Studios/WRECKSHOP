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
    if os.isfile(path.join(ctx.root, "tools/wreckshop.ps1")) then
        local launcher = l.source(ctx, "tools/wreckshop.ps1")
        l.pattern(launcher, "%$Command%s+%-eq%s+'check%-addon'", "tools/wreckshop.ps1")
        l.pattern(launcher, "%$PSScriptRoot[/\\]cargo%.ps1", "tools/wreckshop.ps1")
        l.pattern(launcher, "game/runtime/addon%-worker/build[^\n]-'wreckshop%-worker'", "tools/wreckshop.ps1")
    end
    if os.isfile(path.join(ctx.root, "tools/addons/build.ps1")) then
        l.pattern(l.source(ctx, "tools/addons/build.ps1"), "%$root[/\\]sdk%f[^%w_]", "tools/addons/build.ps1")
    end
    local file = "tools/addons/dotnet/build.ps1"
    if not os.isfile(path.join(ctx.root, file)) then return true end
    local text = l.source(ctx, file):gsub("<#.-#>", ""):gsub("\n[ \t]*#[^\n]*", "")
    l.pattern(text, "%$argsBuild = @%([^%)]*\n%s*'%-p:IncludeSourceRevisionInInformationalVersion=false'", file)
    return true
end
