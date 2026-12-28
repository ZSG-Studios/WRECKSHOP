set_project("WRECKSHOP")
set_xmakever("3.1.3")

task("ws")
    set_menu {
        usage = "xmake ws [options] command [subject]",
        description = "Run WRECKSHOP tooling",
        options = {
            {nil, "offline", "k", nil, "Use cached dependencies"},
            {nil, "steam", "k", nil, "Enable Steamworks in desktop builds, tests, runs or catalog checks"},
            {nil, "engine-tests", "k", nil, "With setup, also install the libraries for Wasmtime's full test suite"},
            {nil, "suite", "kv", nil, "Engine suite from tools/engine/suites.psd1"},
            {nil, "list", "k", nil, "With engine-suite, list the tests instead of running them"},
            {nil, "rebuild", "k", nil, "Rebuild addon artifacts"},
            {nil, "language", "kv", nil, "Comma-separated language IDs"},
            {nil, "label", "kv", nil, "Run label"},
            {nil, "keep", "kv", nil, "Completed runs to keep"},
            {nil, "fetch", "k", nil, "Refresh upstream refs for comparison without merging"},
            {nil, "command", "v", "list", "setup, doctor, list, build, test, run, catalog, addons, check, check-addon, prepare-csharp, website, layout, consumers, consumers-built, abi, target, engine-suite, world, startup, run-history, upstream, stale"},
            {nil, "subject", "v", nil, "Addon or experience ID, catalog selection or upstream project name"}
        }
    }
    on_run(function ()
        import("core.base.option")
        local command, subject = option.get("command"), option.get("subject")
        local tools = path.join(os.projectdir(), "tools")
        local argv = {"-NoProfile", "-File"}
        if option.get("steam") and command ~= "build" and command ~= "test" and command ~= "run" and command ~= "catalog" then
            raise("--steam applies only to build, test, run or catalog")
        end
        if option.get("engine-tests") and command ~= "setup" then
            raise("--engine-tests applies only to setup")
        end
        if (option.get("suite") or option.get("list")) and command ~= "engine-suite" then
            raise("--suite and --list apply only to engine-suite")
        end
        if option.get("fetch") and command ~= "upstream" then
            raise("--fetch applies only to upstream")
        end
        if command == "prepare-csharp" then
            if subject or option.get("rebuild") or option.get("language") or option.get("label") or option.get("keep") then
                raise("prepare-csharp accepts only --offline")
            end
            -- Match the separate package builds used by check-addon to keep Cargo features identical.
            for _, package_name in ipairs({"wreckshop-worker", "wreckshop-dotnet-pack"}) do
                local args = {"-NoProfile", "-File", path.join(tools, "cargo.ps1"), "build", "--locked", "-p", package_name}
                if option.get("offline") then table.insert(args, "--offline") end
                os.execv("pwsh", args)
            end
            return
        end
        if command == "run" or command == "catalog" then
            if option.get("rebuild") or option.get("language") or option.get("label") or option.get("keep") then
                raise("Unexpected build options for " .. command)
            end
            argv = {"-NoProfile", "-File", path.join(tools, "cargo.ps1"), "run", "--locked", "-p", "wreckshop"}
            if option.get("offline") then table.insert(argv, "--offline") end
            if option.get("steam") then
                table.insert(argv, "--features")
                table.insert(argv, "steam")
            end
            if command == "catalog" then
                table.insert(argv, "--")
                table.insert(argv, "--catalog")
                if subject then table.insert(argv, subject) end
            elseif subject then
                raise("run takes no subject")
            end
            os.execv("pwsh", argv)
            return
        end
        if command == "upstream" or command == "run-history" then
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
        if option.get("steam") then table.insert(argv, "-Steam") end
        if option.get("engine-tests") then table.insert(argv, "-EngineTests") end
        if (command == "layout" or command == "target" or command == "consumers") and
            (subject or option.get("offline") or option.get("rebuild") or option.get("language")) then
            raise(command .. " takes only --label and --keep")
        end
        if option.get("rebuild") then table.insert(argv, "-Rebuild") end
        if option.get("list") then table.insert(argv, "-List") end
        for key, flag in pairs({suite = "-Suite", language = "-Language", label = "-RunLabel", keep = "-KeepRuns"}) do
            if option.get(key) then
                table.insert(argv, flag)
                table.insert(argv, option.get(key))
            end
        end
        os.execv("pwsh", argv)
    end)
task_end()
