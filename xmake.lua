set_project("WRECKSHOP")
set_xmakever("3.1.3")

task("linux")
    set_menu {
        usage = "xmake linux [--linker=path --linker-sha256=digest] command",
        description = "Run offline WRECKSHOP Linux x64 CPU and headless tooling",
        options = {
            {nil, "linker", "kv", nil, "Qualified absolute native C compiler driver"},
            {nil, "linker-sha256", "kv", nil, "Reviewed SHA-256 of the native C compiler driver"},
            {nil, "command", "v", nil, "setup, doctor, role-graph, build-server, build-worker, test-server, test-worker, test-world, check-rust-worker, startup-blank"}
        }
    }
    on_run(function ()
        import("core.base.option")
        if not is_host("linux") or os.getenv("WRECKSHOP_VALIDATION_SLOT") ~= nil then
            raise("The Linux task requires the native Linux checkout without a Windows validation slot.")
        end
        local root = os.projectdir()
        local scripts = path.join(root, "tools", "linux")
        local pwsh = path.join(root, ".data", "linux", "tools", "powershell", "pwsh")
        local command = option.get("command")
        local linker, digest = option.get("linker"), option.get("linker-sha256")
        if command == "setup" or command == "doctor" then
            if linker or digest then raise("Setup and doctor take no linker options.") end
            if command == "setup" then
                os.execv("/bin/sh", {path.join(scripts, "bootstrap.sh")})
            else
                os.execv(pwsh, {"-NoProfile", "-NonInteractive", "-File", path.join(scripts, "setup.ps1"), "doctor"})
            end
            return
        end
        local cpu = {["role-graph"] = true, ["build-server"] = true, ["build-worker"] = true,
                     ["test-server"] = true, ["test-worker"] = true, ["test-world"] = true,
                     ["check-rust-worker"] = true, ["startup-blank"] = true}
        if not command or not cpu[command] then raise("Specify a supported Linux command.") end
        if not linker or not digest then raise("Specify --linker and --linker-sha256 for " .. command) end
        os.execv(pwsh, {"-NoProfile", "-NonInteractive", "-File", path.join(scripts, "cpu.ps1"), command,
                        "-Linker", linker, "-LinkerSha256", digest})
    end)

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
            {nil, "server-address", "kv", nil, "Server address for play-client"},
            {nil, "connection-file", "kv", nil, "Connection file for play-client"},
            {nil, "bind", "kv", nil, "Bind address for play-server"},
            {nil, "session-dir", "kv", nil, "Session directory for play-server"},
            {nil, "connection-hooks", "kv", nil, "Connection hook script for live-session or live-pin-capture"},
            {nil, "pins-file", "kv", nil, "Reviewed artifact and scenario pins for live-session"},
            {nil, "guest-sha256", "kv", nil, "Verified Rust guest digest for live-stage"},
            {nil, "timeout-seconds", "kv", nil, "Whole-session timeout for live-session"},
            {nil, "mode", "kv", nil, "Live session mode: Full (default), EarlyMovement, RejoinVariant, or Protocol"},
            {nil, "incompatible-sha256", "kv", nil, "Reviewed incompatible client executable digest for Protocol mode"},
            {nil, "variant", "kv", nil, "Rejoin proof: crash-rejoin-inside-timeout or concurrent-same-player"},
            {nil, "variant-registry-file", "kv", nil, "Reviewed rejoin variant registry for live-session"},
            {nil, "variant-registry-sha256", "kv", nil, "Reviewed SHA-256 of the rejoin variant registry"},
            {nil, "commit", "kv", nil, "Reviewed Git revision for live source pins"},
            {nil, "source-sha256", "kv", nil, "Reviewed source snapshot digest"},
            {nil, "scenario-file", "kv", nil, "Scenario input for live-pin-capture"},
            {nil, "hook-sha256", "kv", nil, "Reviewed connection hook digest"},
            {nil, "protocol-sha256", "kv", nil, "Independently reviewed protocol digest"},
            {nil, "log-directory", "kv", nil, "Raw producer logs for live-normalize"},
            {nil, "interruption-receipt", "kv", nil, "Independent worker interruption receipt for live-normalize"},
            {nil, "peer-expiry-receipt", "kv", nil, "Independent peer expiry receipt for live-normalize"},
            {nil, "role", "kv", nil, "Observed client role for live-frames"},
            {nil, "command", "v", "list", "setup, doctor, list, build, build-client, build-server, build-incompatible-client, play-client, play-server, role-graph, live-session, live-stage, live-pin-snapshot, live-pin-verify, live-project-identity, live-pin-capture, live-normalize, live-compare, live-performance, live-frames, test-live-graph, test-live-compare, test-live-observations, test-live-performance, test-live-impairment, test-live-pins, test-live-rejoin, test-live-replacement, test-live-variants, test-live-trace, test-live-fixtures, test, run, catalog, addons, check, check-addon, prepare-csharp, test-validation-lifecycle, website, layout, consumers, consumers-built, abi, target, world, startup, run-history, upstream, stale"},
            {nil, "subject", "v", nil, "Addon or experience ID, live input path, catalog selection or upstream project name"}
        }
    }
    on_run(function ()
        import("core.base.option")
        if is_host("linux") then
            raise("Use the native Xmake linux task on Linux.")
        end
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
        local role_task = command == "build-client" or command == "build-server" or
                          command == "build-incompatible-client" or
                          command == "play-client" or command == "play-server" or command == "role-graph"
        local role_options = {["server-address"] = "-ServerAddress", ["connection-file"] = "-ConnectionFile",
                              bind = "-Bind", ["session-dir"] = "-SessionDir"}
        local evidence_options = {"commit", "source-sha256", "scenario-file", "hook-sha256", "protocol-sha256",
                                  "log-directory", "interruption-receipt", "peer-expiry-receipt", "role",
                                  "guest-sha256", "connection-hooks"}
        local mode = option.get("mode")
        local incompatible_digest = option.get("incompatible-sha256")
        local variant = option.get("variant")
        local registry = option.get("variant-registry-file")
        local registry_digest = option.get("variant-registry-sha256")
        local variant_options = variant or registry or registry_digest
        if command == "live-session" then
            local hooks = option.get("connection-hooks")
            local pins = option.get("pins-file")
            if not subject or not subject:match("%S") or not hooks or not hooks:match("%S") or
               not pins or not pins:match("%S") or option.get("guest-sha256") or
               option.get("offline") or option.get("steam") or option.get("fetch") or
               option.get("rebuild") or option.get("language") or option.get("keep") or
               option.get("server-address") or option.get("connection-file") or option.get("session-dir") then
                raise("Use live-session <scenario-file> with --pins-file and --connection-hooks, and optional --bind, --label and --timeout-seconds")
            end
            for _, key in ipairs(evidence_options) do
                if key ~= "connection-hooks" and option.get(key) then raise("--" .. key .. " does not apply to live-session") end
            end
            if mode and mode ~= "Full" and mode ~= "EarlyMovement" and mode ~= "RejoinVariant" and mode ~= "Protocol" then
                raise("--mode must be Full, EarlyMovement, RejoinVariant or Protocol.")
            end
            if mode == "Protocol" then
                if not incompatible_digest or #incompatible_digest ~= 64 or not incompatible_digest:match("^%x+$") then
                    raise("--mode=Protocol requires a 64-digit hexadecimal --incompatible-sha256.")
                end
            elseif incompatible_digest then
                raise("--incompatible-sha256 requires --mode=Protocol.")
            end
            if mode == "RejoinVariant" then
                if variant ~= "crash-rejoin-inside-timeout" and variant ~= "concurrent-same-player" then
                    raise("--mode=RejoinVariant requires an approved --variant.")
                end
                if not registry or not registry:match("%S") or registry:match("^%s*%-") or
                   not registry_digest or #registry_digest ~= 64 or not registry_digest:match("^%x+$") then
                    raise("--mode=RejoinVariant requires --variant-registry-file and a 64-digit hexadecimal --variant-registry-sha256.")
                end
            elseif variant_options then
                raise("Variant options require --mode=RejoinVariant.")
            end
            local args = {"-NoProfile", "-NonInteractive", "-File", path.join(tools, "live", "session.ps1"),
                          "-ScenarioFile", subject, "-ConnectionHooks", hooks, "-PinsFile", pins}
            if mode then
                table.insert(args, "-Mode")
                table.insert(args, mode)
            end
            if mode == "RejoinVariant" then
                table.insert(args, "-Variant")
                table.insert(args, variant)
                table.insert(args, "-VariantRegistryFile")
                table.insert(args, registry)
                table.insert(args, "-VariantRegistrySha256")
                table.insert(args, registry_digest:upper())
            end
            if mode == "Protocol" then
                table.insert(args, "-IncompatibleSha256")
                table.insert(args, incompatible_digest:upper())
            end
            for key, flag in pairs({bind = "-Bind", label = "-RunLabel", ["timeout-seconds"] = "-TimeoutSeconds"}) do
                if option.get(key) then
                    table.insert(args, flag)
                    table.insert(args, option.get(key))
                end
            end
            os.execv("pwsh", args)
            return
        end
        if option.get("pins-file") or option.get("timeout-seconds") then
            raise("--pins-file and --timeout-seconds apply only to live-session")
        end
        if mode or variant_options then raise("Session mode and variant options apply only to live-session.") end
        if incompatible_digest then raise("--incompatible-sha256 applies only to live-session.") end
        local pins_script = path.join(tools, "live", "pins.ps1")
        local live_scripts = {
            ["live-stage"] = {path.join(tools, "live", "stage.ps1"), "-RunDirectory",
                              required = {["guest-sha256"] = "-GuestSha256"}},
            ["live-pin-snapshot"] = {pins_script, mode = "-Snapshot"},
            ["live-pin-verify"] = {pins_script, mode = "-VerifySource",
                                   required = {commit = "-Commit", ["source-sha256"] = "-ExpectedSourceSha256"}},
            ["live-project-identity"] = {pins_script, "-StageManifest", mode = "-ProjectIdentity",
                                         optional = {["protocol-sha256"] = "-ProtocolSha256"}},
            ["live-pin-capture"] = {pins_script, "-StageManifest",
                                   required = {commit = "-Commit", ["source-sha256"] = "-ExpectedSourceSha256",
                                               ["scenario-file"] = "-ScenarioFile", ["connection-hooks"] = "-ConnectionHooks",
                                               ["hook-sha256"] = "-HookSha256", ["protocol-sha256"] = "-ProtocolSha256"}},
            ["live-normalize"] = {path.join(tools, "wreckshop.ps1"), "-ValidationDirectory", mode = "live-normalize",
                                 required = {["log-directory"] = "-LogDirectory"},
                                 optional = {["interruption-receipt"] = "-InterruptionReceiptFile",
                                             ["peer-expiry-receipt"] = "-PeerExpiryReceiptFile"}},
            ["live-compare"] = {path.join(tools, "tests", "multiplayer", "compare.ps1"), "-TracePath"},
            ["live-performance"] = {path.join(tools, "live", "performance.ps1"), "-ManifestPath"},
            ["live-frames"] = {path.join(tools, "tests", "multiplayer", "frames.ps1"), "-ValidationDirectory",
                               optional = {role = "-Role"}},
            ["test-live-graph"] = {path.join(tools, "tests", "multiplayer", "graph-cases.ps1")},
            ["test-live-compare"] = {path.join(tools, "tests", "multiplayer", "compare-cases.ps1")},
            ["test-live-observations"] = {path.join(tools, "tests", "multiplayer", "observations.ps1")},
            ["test-live-performance"] = {path.join(tools, "tests", "multiplayer", "performance-cases.ps1")},
            ["test-live-impairment"] = {path.join(tools, "tests", "multiplayer", "impairment-cases.ps1")},
            ["test-live-pins"] = {path.join(tools, "tests", "multiplayer", "pins-cases.ps1")},
            ["test-live-rejoin"] = {path.join(tools, "tests", "multiplayer", "rejoin-cases.ps1")},
            ["test-live-replacement"] = {path.join(tools, "tests", "multiplayer", "replacement-cases.ps1")},
            ["test-live-variants"] = {path.join(tools, "tests", "multiplayer", "variants-cases.ps1")},
            ["test-live-trace"] = {path.join(tools, "tests", "multiplayer", "trace-cases.ps1")},
            ["test-live-fixtures"] = {path.join(tools, "tests", "multiplayer", "runner-cases.ps1")}
        }
        local live_script = live_scripts[command]
        if live_script then
            if (subject ~= nil) ~= (live_script[2] ~= nil) or
               (option.get("offline") and not command:match("^test%-live%-")) or
               option.get("steam") or option.get("fetch") or option.get("rebuild") or
               option.get("language") or option.get("label") or option.get("keep") or
               option.get("server-address") or option.get("connection-file") or option.get("session-dir") or option.get("bind") then
                raise("Unexpected or missing arguments for " .. command)
            end
            local args = {"-NoProfile", "-NonInteractive", "-File", live_script[1]}
            if live_script.mode then table.insert(args, live_script.mode) end
            if live_script[2] then
                table.insert(args, live_script[2])
                table.insert(args, subject)
            end
            local required, optional = live_script.required or {}, live_script.optional or {}
            for _, key in ipairs(evidence_options) do
                local value = option.get(key)
                local flag = required[key] or optional[key]
                if (value and not flag) or (required[key] and not value) then
                    raise("Unexpected or missing --" .. key .. " for " .. command)
                end
                if value then
                    table.insert(args, flag)
                    table.insert(args, value)
                end
            end
            os.execv("pwsh", args)
            return
        end
        for _, key in ipairs(evidence_options) do
            if option.get(key) then raise("--" .. key .. " requires a matching live evidence command") end
        end
        if role_task then
            if option.get("steam") or option.get("fetch") or option.get("rebuild") or
               option.get("language") or option.get("label") or option.get("keep") then
                raise("Unsupported option for " .. command)
            end
            table.insert(argv, path.join(tools, "wreckshop.ps1"))
            table.insert(argv, command)
            if subject then table.insert(argv, subject) end
            if option.get("offline") then table.insert(argv, "-Offline") end
            for key, flag in pairs(role_options) do
                if option.get(key) then
                    table.insert(argv, flag)
                    table.insert(argv, option.get(key))
                end
            end
            os.execv("pwsh", argv)
            return
        end
        for key in pairs(role_options) do
            if option.get(key) then raise("--" .. key .. " applies only to a live play command") end
        end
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
