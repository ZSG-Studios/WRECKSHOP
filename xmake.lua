set_project("WRECKSHOP")
set_xmakever("3.1.3")

task("ws")
    set_menu {
        usage = "xmake ws [options] command [addon]",
        description = "Run WRECKSHOP tooling",
        options = {
            {nil, "offline", "k", nil, "Use cached dependencies"},
            {nil, "rebuild", "k", nil, "Rebuild addon artifacts"},
            {nil, "language", "kv", nil, "Comma-separated language IDs"},
            {nil, "label", "kv", nil, "Run label"},
            {nil, "keep", "kv", nil, "Completed runs to keep"},
            {nil, "command", "v", "list", "setup, doctor, list, build, test, addons, check, check-addon, website"},
            {nil, "addon", "v", nil, "Addon ID for check-addon"}
        }
    }
    on_run(function ()
        import("core.base.option")
        local argv = {"-NoProfile", "-File", path.join(os.projectdir(), "tools", "wreckshop.ps1"), option.get("command")}
        if option.get("addon") then table.insert(argv, option.get("addon")) end
        if option.get("offline") then table.insert(argv, "-Offline") end
        if option.get("rebuild") then table.insert(argv, "-Rebuild") end
        for key, flag in pairs({language = "-Language", label = "-RunLabel", keep = "-KeepRuns"}) do
            if option.get(key) then
                table.insert(argv, flag)
                table.insert(argv, option.get(key))
            end
        end
        os.execv("pwsh", argv)
    end)
task_end()
