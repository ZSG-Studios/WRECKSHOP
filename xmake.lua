set_project("WRECKSHOP")
set_xmakever("3.1.3")

task("ws")
    set_menu {
        usage = "xmake ws [options] command [subject]",
        description = "Run WRECKSHOP tooling",
        options = {
            {nil, "offline", "k", nil, "Use cached dependencies"},
            {nil, "rebuild", "k", nil, "Rebuild addon artifacts"},
            {nil, "language", "kv", nil, "Comma-separated language IDs"},
            {nil, "label", "kv", nil, "Run label"},
            {nil, "keep", "kv", nil, "Completed runs to keep"},
            {nil, "fetch", "k", nil, "Refresh upstream refs for comparison without merging"},
            {nil, "command", "v", "list", "setup, doctor, list, build, test, addons, check, check-addon, website, layout, run-history, upstream"},
            {nil, "subject", "v", nil, "Addon ID for check-addon or project name for upstream"}
        }
    }
    on_run(function ()
        import("core.base.option")
        local command, subject = option.get("command"), option.get("subject")
        local tools = path.join(os.projectdir(), "tools")
        local argv = {"-NoProfile", "-File"}
        if option.get("fetch") and command ~= "upstream" then
            raise("--fetch applies only to upstream")
        end
        if command == "upstream" or command == "layout" or command == "run-history" then
            if option.get("offline") or option.get("rebuild") or option.get("language") or option.get("label") or option.get("keep") then
                raise("Build options do not apply to " .. command)
            end
            if command == "upstream" then
                table.insert(argv, path.join(tools, "upstream.ps1"))
                if subject then table.insert(argv, subject) end
                if option.get("fetch") then table.insert(argv, "-Fetch") end
            else
                if subject then raise(command .. " takes no subject") end
                table.insert(argv, path.join(tools, "tests", command .. ".ps1"))
            end
            os.execv("pwsh", argv)
            return
        end
        table.insert(argv, path.join(tools, "wreckshop.ps1"))
        table.insert(argv, command)
        if subject then table.insert(argv, subject) end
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
