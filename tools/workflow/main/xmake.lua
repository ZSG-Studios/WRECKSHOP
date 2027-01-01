set_project("WRECKSHOP MAIN")
set_xmakever("3.1.3")

-- A separate task keeps the mailbox independent of game builds and releases.
task("ws")
    set_menu {
        usage = "xmake ws -P <main-tool> --offline build|test [case] or --offline --cli-sha256=<sha256> codex <issue-command>",
        description = "Build, test or run an approved public issue command with the local MAIN tool",
        options = {
            {nil, "offline", "k", nil, "Use the local package cache"},
            {nil, "private-cache", "k", nil, "Use the separately seeded workflow cache"},
            {nil, "linker", "kv", nil, "Reviewed native linker on Unix"},
            {nil, "linker-sha256", "kv", nil, "SHA-256 of the native linker"},
            {nil, "sdkroot", "kv", nil, "Reviewed macOS SDK path"},
            {nil, "cli-sha256", "kv", nil, "SHA-256 of the approved built MAIN executable"},
            {nil, "command", "v", nil, "build, test or codex"},
            {nil, "case", "v", nil, "Integration test file stem or Codex issue command"}
        }
    }
    on_run(function ()
        import("core.base.option")
        local action, case = option.get("command"), option.get("case")
        assert(option.get("offline") and (action == "build" or action == "test" or action == "codex"),
            "Expected --offline build, test or codex")
        local cli_sha = option.get("cli-sha256")
        assert(action == "codex" or cli_sha == nil, "CLI SHA-256 is only valid for codex")
        local project = os.projectdir()
        local checks
        if case ~= nil and action ~= "codex" then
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
        if action == "codex" then
            local commands = {["check-issues"]=true, ["generate-issue-index"]=true,
                ["archive-issues"]=true, ["check-issue-archives"]=true}
            assert(commands[case], "Expected a public Codex issue command")
            assert(type(cli_sha) == "string" and #cli_sha == 64 and cli_sha:match("^%x+$"),
                "Expected --cli-sha256 for the approved built MAIN executable")
            assert(not option.get("private-cache") and option.get("linker") == nil and
                option.get("linker-sha256") == nil and option.get("sdkroot") == nil,
                "Build options cannot be used with a built MAIN executable")
            assert(project == path.join(root,"tools/workflow/main") and not os.islink(root),
                "Use the isolated workflow MAIN project in the main checkout")
            local opts = {rootdir=root,anonymous=true}
            local platform = import("tools.pipeline.core.platform",opts).resolve(root)
            assert(platform.can_execute,"Expected a supported native workflow MAIN host")
            local windows = platform.host == "windows"
            local manifest = path.join(root,"tools/pipeline/backends",platform.host,
                windows and "rust.json" or "toolchain.json")
            local data = import("tools.pipeline.core.data",opts)
            local triple = data.read(manifest).Target
            assert(type(triple) == "string" and triple:match("^[a-z0-9][a-z0-9_%-]+$"),
                "Invalid native workflow MAIN target")
            local directory = root
            local parts = {".data"}
            if not windows then table.insert(parts,platform.host) end
            table.join2(parts,{"build","workflow","main",triple,"debug"})
            for _, part in ipairs(parts) do
                directory = path.join(directory,part)
                assert(os.isdir(directory) and not os.islink(directory),"Missing or linked workflow MAIN build directory")
            end
            local executable = path.join(directory,"wreckshop-main"..platform.exe_suffix)
            local files = import("tools.pipeline.domains.build.files",opts)
            assert(files.file_hash(executable) == cli_sha:upper(),"Workflow MAIN executable SHA-256 differs")
            -- Inherit streams so the register bytes and CLI diagnostics are untouched.
            local build_process = import("tools.pipeline.domains.build.process",opts)
            local status, reason = build_process.guarded(platform.host,function ()
                local code, diagnostic = os.execv(executable,{"--root",root,"codex",case},{curdir=root,try=true})
                return code, diagnostic
            end)
            assert(type(status) == "number" and status >= 0, "Cannot run the approved MAIN executable: "..tostring(reason))
            if status ~= 0 then os.exit(status) end
            return
        end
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
