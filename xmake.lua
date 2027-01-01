set_project("WRECKSHOP")
set_xmakever("3.1.3")

task("ws")
    set_menu {
        usage = "xmake ws [options] command [subject]",
        description = "Build, launch or verify WRECKSHOP on the selected platform",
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
            {nil, "connection-hooks", "kv", nil, "Reviewed opaque hook input for live-session or live-pin-capture"},
            {nil, "pins-file", "kv", nil, "Reviewed artifact and scenario pins for live-session"},
            {nil, "guest-sha256", "kv", nil, "Verified Rust guest digest for live-stage"},
            {nil, "compact-role-publication-sha256", "kv", nil, "Reviewed compact Windows development role publication digest"},
            {nil, "timeout-seconds", "kv", nil, "Whole-session timeout for live-session"},
            {nil, "mode", "kv", nil, "Live session mode: Full (default), EarlyMovement, RejoinVariant, Protocol, OfflineLocal, LaneLimit, PendingConnection, Steady, H11, GameplayZero, GameplayImpaired or ContactDenial"},
            {nil, "ordinary-full-fixture-sha256", "kv", nil, "Reviewed original scenario SHA-256 for explicitly selected Full live-session"},
            {nil, "contact-denial-fixture-sha256", "kv", nil, "Reviewed original ContactDenial fixture SHA-256"},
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
            {nil, "full-display-review-input", "kv", nil, "Independent closed Full display review input JSON"},
            {nil, "full-display-review-input-sha256", "kv", nil, "Reviewer-approved SHA-256 of the Full display review input"},
            {nil, "review-input", "kv", nil, "Independent closed review input JSON"},
            {nil, "review-input-sha256", "kv", nil, "Reviewer-approved SHA-256 of the review input JSON"},
            {nil, "trial-mode", "kv", nil, "GameplayZero or GameplayImpaired for trial stage and pins"},
            {nil, "trial-profile-sha256", "kv", nil, "Independent trial profile digest for live-pin-capture"},
            {nil, "trial-mismatch-release", "kv", nil, "Reviewed selected mismatch role release JSON for live-pin-capture"},
            {nil, "trial-mismatch-release-sha256", "kv", nil, "Independent selected mismatch role release digest"},
            {nil, "trial-mismatch-sha256", "kv", nil, "Independent trial mismatch image digest for live-project-identity"},
            {nil, "role", "kv", nil, "Observed client role for live-frames"},
            {nil, "test-inputs", "kv", nil, "JSON object mapping selected suite names to input objects"},
            {nil, "resume-from", "kv", nil, "Continue the same failed registered verification from its original run UUID"},
            {nil, "target-os", "kv", nil, "Target OS (windows, linux or macos)"},
            {nil, "target-arch", "kv", nil, "Target architecture (x86_64 or aarch64)"},
            {nil, "inputs", "kv", nil, "Command input JSON object"},
            {nil, "sdkroot", "kv", nil, "Apple SDK directory for native launch and fixture tools"},
            {nil, "diagnostic", "k", nil, "Collect diagnostic evidence only, never a passing batch"},
            {nil, "linker", "kv", nil, "Qualified absolute native compiler driver"},
            {nil, "linker-sha256", "kv", nil, "Reviewed compiler driver digest"},
            {nil, "command", "v", "list", "setup, doctor, list, test-list, test-suite, test-case, test-batch, schedule, build, build-compact-dev, build-client, build-server, build-worker, build-incompatible-client, build-trial-client, build-trial-server, build-trial-incompatible-client, play-client, play-server, role-graph, live-session, live-stage, live-pin-snapshot, live-pin-verify, live-project-identity, live-pin-capture, live-normalize, live-rejoin-review, live-gameplay-review, live-compare, live-performance, live-frames, live-rendering-review, test-live-graph, test-live-compare, test-live-observations, test-live-performance, test-live-impairment, test-live-simulator, test-live-contact-denial, test-live-pins, test-live-trial-routing, test-live-trial-closure, test-live-trial-rust, test-live-rejoin, test-live-replacement, test-live-variants, test-live-trace, test-live-fixtures, test, test-server, run, catalog, addons, check, check-addon, prepare-csharp, test-validation-lifecycle, validation-lifecycle, init-slot, recover-slot, complete-slot, slot-consumer, website, layout, consumers, consumers-built, abi, target, world, startup, run-history, upstream, upstream-check, stale, package, notices, test-worker, test-world, check-rust-worker, startup-blank"},
            {nil, "subject", "v", nil, "Suite, suite/case, explicit batch, role, package or evidence path"}
        }
    }
    on_run(function ()
        local root = path.absolute(os.projectdir())
        local entry = import("core.entry", {rootdir = path.join(root, "tools", "pipeline"), anonymous = true})
        entry.main_task(root)
    end)

-- Compatibility spelling keeps the reviewed Linux linker pair. No separate bootstrap.
task("linux")
    set_menu {
        usage = "xmake linux [--linker=path --linker-sha256=digest] command [selector]",
        description = "Compatibility spelling for native Linux x64 commands",
        options = {
            {nil, "linker", "kv", nil, "Qualified absolute native compiler driver"},
            {nil, "linker-sha256", "kv", nil, "Reviewed compiler driver digest"},
            {nil, "command", "v", nil, "setup, doctor, role-graph, build-server, build-worker, test-server, test-worker, test-world, check-rust-worker, startup-blank, test-list, test-suite, test-case, test-batch"},
            {nil, "selector", "v", nil, "Linux CPU suite, suite/case or comma-separated batch"}
        }
    }
    on_run(function ()
        local root = path.absolute(os.projectdir())
        local entry = import("core.entry", {rootdir = path.join(root, "tools", "pipeline"), anonymous = true})
        entry.main_task(root, true)
    end)

-- The Rust lifecycle process supplies the checkout, live slot identity and
-- isolated environment. This task never dispatches through the primary entry.
task("ws-slot")
    set_menu {
        usage = "xmake ws-slot [options] command [subject]",
        description = "Internal lifecycle child for the active validation slot, job and step",
        options = {
            {nil, "offline", "k", nil, "Use the slot cache"},
            {nil, "rebuild", "k", nil, "Rebuild selected guest artifacts"},
            {nil, "language", "kv", nil, "Selected language IDs"},
            {nil, "label", "kv", nil, "Run label"},
            {nil, "keep", "kv", nil, "Completed runs to retain"},
            {nil, "command", "v", nil, "setup, doctor, layout, build, test, catalog, check, check-addon, startup"},
            {nil, "subject", "v", nil, "Experience or package"}
        }
    }
    on_run(function ()
        local root = path.absolute(os.projectdir())
        local slot = import("core.slot", {rootdir = path.join(root, "tools", "pipeline"), anonymous = true})
        slot.main_task(root)
    end)

-- A layout consumer tests the real command parser against case-owned copies.
-- This entry cannot operate on the owner checkout or execute a slot step.
task("ws-slot-fixture")
    set_menu {
        usage = "xmake ws-slot-fixture --offline command [subject]",
        description = "Internal layout fixture for a case-owned checkout in the active step",
        options = {
            {nil, "offline", "k", nil, "No downloads"},
            {nil, "language", "kv", nil, "Catalog selector"},
            {nil, "test-inputs", "kv", nil, "Case-owned startup refusal input on a host without lifetime accounting"},
            {nil, "command", "v", nil, "Fixture operation"},
            {nil, "subject", "v", nil, "Registered fixture subject"}
        }
    }
    on_run(function ()
        local root = path.absolute(os.projectdir())
        local entry = import("core.entry", {rootdir = path.join(root, "tools", "pipeline"), anonymous = true})
        entry.fixture_task(root)
    end)
