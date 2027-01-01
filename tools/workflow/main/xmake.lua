set_project("WRECKSHOP MAIN")
set_xmakever("3.1.3")

-- A separate task keeps the mailbox independent of game builds and releases.
task("ws")
    set_menu {
        usage = "xmake ws -P <main-tool> --offline build|test [case]",
        description = "Build the local MAIN tool or exercise only its isolated fixtures",
        options = {
            {nil, "offline", "k", nil, "Use the local package cache"},
            {nil, "private-cache", "k", nil, "Use the separately seeded workflow cache"},
            {nil, "linker", "kv", nil, "Reviewed native linker on Unix"},
            {nil, "linker-sha256", "kv", nil, "SHA-256 of the native linker"},
            {nil, "sdkroot", "kv", nil, "Reviewed macOS SDK path"},
            {nil, "command", "v", nil, "build or test"},
            {nil, "case", "v", nil, "Optional integration test file name without extension"}
        }
    }
    on_run(function ()
        import("core.base.option")
        local action, case = option.get("command"), option.get("case")
        assert(option.get("offline") and (action == "build" or action == "test"), "Expected --offline build or test")
        local project = os.projectdir()
        local checks
        if case ~= nil then
            assert(action=="test" and type(case)=="string" and case:match("^[a-z][a-z0-9_]*$"),
                "Unknown MAIN check")
            local groups = {
                grants = {"grant_current", "grant_ambiguous", "grant_identity"},
                messages = {"message_ack", "message_transfer"},
            }
            checks = groups[case] or {case}
            for _, name in ipairs(checks) do
                assert(os.isfile(path.join(project,"tests",name..".rs")), "Unknown MAIN check")
            end
        end
        local root = project
        for _ = 1, 4 do
            root = assert(path.directory(root), "Cannot resolve the WRECKSHOP checkout")
            if os.isfile(path.join(root, ".git/HEAD")) then break end
        end
        assert(os.isfile(path.join(root,".git/HEAD")) and
            io.readfile(path.join(root,".git/HEAD")):trim() == "ref: refs/heads/main", "Use the main checkout")
        assert(not os.getenv("WRECKSHOP_VALIDATION_SLOT"), "No game validation slot for this tool")
        local cfg = {root=root, command="workflow-main", offline=true, inputs={
            Linker=option.get("linker"), LinkerSha256=option.get("linker-sha256"), SDKROOT=option.get("sdkroot")
        }}
        local env = import("tools.pipeline.domains.build.environment", {rootdir=root,anonymous=true}).resolve(cfg)
        local cargo = import("tools.pipeline.domains.build.cargo", {rootdir=root,anonymous=true})
        local target = path.join(env.data,"build/workflow/main")
        if option.get("private-cache") then
            env.cargo_home = path.join(env.data,"cache/workflow/main")
            assert(os.isdir(env.cargo_home) and not os.islink(env.cargo_home),"Missing private workflow cache")
            env.envs.CARGO_HOME = env.cargo_home
        end
        env.envs.WS_MAIN_TMP = env.temp
        env.envs.CARGO_INCREMENTAL = "0"
        local args = {action, "--offline", "--locked", "--manifest-path", path.join(project,"Cargo.toml"),
            "--target",env.target_triple,"--target-dir",target}
        if checks then
            for _, name in ipairs(checks) do
                table.insert(args,"--test")
                table.insert(args,name)
            end
        elseif action=="test" then
            table.insert(args,"--tests")
            table.insert(args,"--no-fail-fast")
        end
        local stdout, stderr = cargo.invoke(cfg,env,args,{curdir=root})
        if #stdout > 0 then print("%s",stdout) end
        if #stderr > 0 then print("%s",stderr) end
        if action=="build" then
            local exe = path.join(target,env.target_triple,"debug","wreckshop-main"..env.exe_suffix)
            print("%s  %s",env.files.file_hash(exe),exe)
        end
    end)
task_end()
