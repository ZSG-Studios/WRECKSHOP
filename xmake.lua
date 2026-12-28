set_project("WRECKSHOP")
set_xmakever("3.1.3")

task("ws")
    set_menu {
        usage = "xmake ws [options] command [subject]",
        description = "Run WRECKSHOP tooling",
        options = {
            {nil, "offline", "k", nil, "Use cached dependencies"},
            {nil, "steam", "k", nil, "Enable Steamworks in desktop builds, tests, runs or catalog checks"},
            {nil, "rebuild", "k", nil, "Rebuild addon artifacts"},
            {nil, "language", "kv", nil, "Comma-separated language IDs"},
            {nil, "label", "kv", nil, "Run label"},
            {nil, "keep", "kv", nil, "Completed runs to keep"},
            {nil, "fetch", "k", nil, "Refresh upstream refs for comparison without merging"},
            {nil, "command", "v", "list", "setup, doctor, list, build, test, run, catalog, addons, check, check-addon, prepare-csharp, test-validation-lifecycle, website, layout, consumers, consumers-built, abi, target, world, startup, run-history, upstream, stale"},
            {nil, "subject", "v", nil, "Addon or experience ID, catalog selection or upstream project name"}
        }
    }
    on_run(function ()
        import("core.base.option")
        local command, subject = option.get("command"), option.get("subject")
        -- Also refuse unsupported paths when ws is reached directly, before any child command.
        local validation_slot = os.getenv("WRECKSHOP_VALIDATION_SLOT")
        if validation_slot ~= nil then
            local allowed = {setup=true, doctor=true, layout=true, build=true, test=true,
                             catalog=true, check=true, ["check-addon"]=true, startup=true}
            if #validation_slot > 24 or not validation_slot:match("^[a-z][a-z0-9-]*$") or
               validation_slot:find("--", 1, true) or validation_slot:sub(-1) == "-" or
               not allowed[command] or option.get("steam") or option.get("fetch") then
                raise("Unsupported validation-slot command, label or option")
            end
        end
        local tools = path.join(os.projectdir(), "tools")
        local argv = {"-NoProfile", "-File"}
        if option.get("steam") and command ~= "build" and command ~= "test" and command ~= "run" and command ~= "catalog" then
            raise("--steam applies only to build, test, run or catalog")
        end
        if option.get("fetch") and command ~= "upstream" then
            raise("--fetch applies only to upstream")
        end
        if command == "test-validation-lifecycle" then
            if subject or option.get("steam") or option.get("fetch") or option.get("rebuild") or
               option.get("language") or option.get("label") or option.get("keep") then
                raise("test-validation-lifecycle takes no subject or build options")
            end
            os.execv("pwsh", {"-NoProfile", "-NonInteractive", "-File", path.join(tools, "tests", "validation-lifecycle.ps1")})
            return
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
        if (command == "layout" or command == "target" or command == "consumers") and
            (subject or option.get("offline") or option.get("rebuild") or option.get("language")) then
            raise(command .. " takes only --label and --keep")
        end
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
