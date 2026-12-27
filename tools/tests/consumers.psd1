# Frozen list for R0: legacy consumers, fixtures, adapters, exports and scenarios.
# Written by hand from the plan and S0-5.md. Today's names live here only, so the
# S0-3 rename changes this file once.
@{
    Version = 1

    Names = @{
        # A tracked or new file outside engine/ that matches this is a consumer.
        Search = 'movement|egp|sdk/runtimes|--catalog|--check-addon'
        # Case-sensitive. Every distinct match outside documents and tools/tests/ must be listed.
        SymbolPattern = '\begp_[a-z0-9_]+'
        Exports = @{
            direct = 'egp_buffer', 'egp_exchange'
            script = 'egp_buffer', 'egp_load', 'egp_exchange'
            dotnet = 'egp_buffer', 'egp_exchange', 'egp_managed_alloc', 'egp_managed_load', 'egp_managed_proof', 'egp_managed_features', 'egp_managed_ticks'
        }
        BundleTag = 'EGPD'
        EntryAssembly = 'Egp.Addon.dll'
        ManagedNamespace = 'Egp.Managed'
    }

    # Each file needs a disposition: keep, migrate or rename. A path ending in / covers a folder.
    Consumers = @(
        @{ Id = 'C01'; Path = 'game/runtime/addon-host/sources.rs'; Disposition = 'migrate'; Note = 'Embedded movement definitions, moved here by the shared resolver.' }
        @{ Id = 'C02'; Path = 'tools/tests/layout.ps1'; Disposition = 'migrate'; Note = 'Migrated under N0-REG.' }
        @{ Id = 'C03'; Path = 'tools/addons/build.ps1'; Disposition = 'migrate'; Note = 'Migrated under N0-REG.' }
        @{ Id = 'C04'; Path = 'tools/addons/dotnet/build.ps1'; Disposition = 'migrate'; Note = 'Assembly names come from the inventory. Bundle writer: see Adapters.' }
        @{ Id = 'C05'; Path = 'tools/wreckshop.ps1'; Disposition = 'migrate'; Note = 'Migrated under N0-REG.' }
        @{ Id = 'C06'; Path = 'tools/retention.ps1'; Disposition = 'migrate'; Note = 'Subjects come from the inventory; names no fixture since N0-REG.' }
        @{ Id = 'C07'; Path = 'tools/runs.ps1'; Disposition = 'migrate'; Note = 'Run-name claims; names no fixture.' }
        @{ Id = 'C08'; Path = 'tools/tests/run-history.ps1'; Disposition = 'keep'; Note = 'Uses a movement subject.' }
        @{ Id = 'C09'; Path = 'xmake.lua'; Disposition = 'keep'; Note = 'Consumes by command name.'; Holds = 'check-addon' }
        @{ Id = 'C10'; Path = 'sdk/abi/abi.h'; Disposition = 'rename'; Note = 'Movement v2 header. Record bytes unchanged.' }
        @{ Id = 'C11'; Path = 'game/runtime/addon-worker/src/check.rs'; Disposition = 'rename'; Note = 'Worker movement vectors.' }
        @{ Id = 'C12'; Path = 'sdk/runtimes/dotnet/reactor.c'; Disposition = 'rename'; Note = 'Managed exports and bundle tag.' }
        @{ Id = 'C13'; Path = 'addons/rust/movement/shared/src/bridge.rs'; Disposition = 'rename'; Note = 'Reference guest for the v2 records.' }
        @{ Id = 'C14'; Path = 'addons/'; Disposition = 'rename'; Note = 'The other ten movement guests. Owners come from expected.psd1.' }
        @{ Id = 'C15'; Path = 'tools/tests/discovery.ps1'; Disposition = 'keep'; Note = 'Discovery controls use movement packages.' }
        @{ Id = 'C16'; Path = 'markdowns/wasm.md'; Disposition = 'rename'; Note = 'Documents the movement commands.' }
        @{ Id = 'D01'; Path = 'game/main.rs'; Disposition = 'keep'; Note = '--catalog entry.' }
        @{ Id = 'D02'; Path = 'game/runtime/addon-worker/src/main.rs'; Disposition = 'keep'; Note = '--check-addon entry.' }
        @{ Id = 'D03'; Path = 'game/runtime/bindings/mod.rs'; Disposition = 'rename'; Note = 'Host record types.' }
        @{ Id = 'D04'; Path = 'sdk/languages/csharp/Bridge.cs'; Disposition = 'rename'; Note = 'C# SDK.' }
        @{ Id = 'D05'; Path = 'sdk/languages/csharp/Tick.cs'; Disposition = 'rename'; Note = 'C# SDK.' }
        @{ Id = 'D06'; Path = 'sdk/languages/csharp/Egp.Managed.Sdk.csproj'; Disposition = 'rename'; Note = 'C# SDK project; the name carries the old prefix.' }
        @{ Id = 'D07'; Path = 'tools/addons/direct.ps1'; Disposition = 'keep'; Note = 'Builds the direct guests.' }
        @{ Id = 'D08'; Path = 'tools/addons/scripts.ps1'; Disposition = 'rename'; Note = 'Builds the script guests and names exports.' }
        @{ Id = 'D09'; Path = 'tools/addons/catalog.psd1'; Disposition = 'keep'; Note = 'Language IDs and payload names.' }
        @{ Id = 'D10'; Path = 'tools/website/build.ps1'; Disposition = 'keep'; Note = 'Requires movement-rust in the built guide.' }
        @{ Id = 'D11'; Path = 'game/runtime/addon-host/tests.rs'; Disposition = 'keep'; Note = 'Loader regression cases.' }
        @{ Id = 'D12'; Path = 'tools/discovery.ps1'; Disposition = 'keep'; Note = 'Compares the movement inventory.' }
        @{ Id = 'D13'; Path = 'tools/tests/expected.psd1'; Disposition = 'rename'; Note = 'Expected inventory.' }
        @{ Id = 'D14'; Path = 'tools/tests/consumers.psd1'; Disposition = 'rename'; Note = 'This list.' }
        @{ Id = 'D15'; Path = 'tools/consumers.ps1'; Disposition = 'keep'; Note = 'R0 checks.' }
        @{ Id = 'D16'; Path = 'tools/tests/consumers.ps1'; Disposition = 'rename'; Note = 'R0 controls.' }
        @{ Id = 'D17'; Path = 'tools/tests/consumers-built.ps1'; Disposition = 'keep'; Note = 'R0 checks on built artifacts.' }
        @{ Id = 'D18'; Path = 'README.md'; Disposition = 'rename'; Note = 'Document.' }
        @{ Id = 'D19'; Path = 'AGENTS.md'; Disposition = 'rename'; Note = 'Document.' }
        @{ Id = 'D20'; Path = 'CLAUDE.md'; Disposition = 'keep'; Note = 'Names the old project.' }
        @{ Id = 'D21'; Path = 'THIRD-PARTY-NOTICES.md'; Disposition = 'keep'; Note = 'Provenance. Wording is with Server.' }
        @{ Id = 'D22'; Path = 'experiences/README.md'; Disposition = 'rename'; Note = 'Document.' }
        @{ Id = 'D23'; Path = 'sdk/README.md'; Disposition = 'rename'; Note = 'Document.' }
        @{ Id = 'D24'; Path = 'sdk/languages/README.md'; Disposition = 'rename'; Note = 'Document.' }
        @{ Id = 'D25'; Path = 'sdk/shaders/README.md'; Disposition = 'keep'; Note = 'Document.' }
        @{ Id = 'D26'; Path = 'markdowns/'; Disposition = 'rename'; Note = 'Plan and procedures. Update with the change that alters a name.' }
        @{ Id = 'D27'; Path = 'documents/'; Disposition = 'rename'; Note = 'Public guides.' }
    )

    # Matches the search but consumes nothing.
    Excluded = @(
        @{ Path = 'website/package-lock.json'; Reason = 'Letters inside a package integrity hash.' }
    )

    # Every file in these folders needs a decision: shim (name the API), rewrite or keep.
    AdapterFolders = 'sdk/runtimes', 'tools/addons/dotnet'
    Adapters = @(
        @{ Path = 'sdk/runtimes/quickjs/adapter.c'; Decision = 'shim'; Api = 'JSValue, JS_IsException, JS_IsFunction, JS_FreeValue, JS_UNDEFINED (inline and macro)' }
        @{ Path = 'sdk/runtimes/luau/adapter.cpp'; Decision = 'shim'; Api = 'lua_cpcall, lua_pcall, luaL_error, luaL_sandbox (C++ exceptions)' }
        @{ Path = 'sdk/runtimes/dotnet/reactor.c'; Decision = 'shim'; Api = 'Mono embedding, MONO_ENTER_GC_UNSAFE, driver.h' }
        @{ Path = 'sdk/runtimes/dotnet/defer.h'; Decision = 'shim'; Api = 'mono_install_assembly_preload_hook, mono_image_open_from_data_with_name' }
        @{ Path = 'sdk/runtimes/dotnet/framework.s'; Decision = 'shim'; Api = 'CoreLib incbin and the copy_passive trap the packer replaces' }
        @{ Path = 'sdk/runtimes/dotnet/network-deny.c'; Decision = 'shim'; Api = 'socket symbol System.Native links against' }
        @{ Path = 'sdk/runtimes/dotnet/noncrypto.h'; Decision = 'shim'; Api = 'guest_noncrypto_bytes in the Mono pinvoke table' }
        # The old file goes in the same change as its replacement: then set State done and name it.
        @{ Path = 'tools/addons/dotnet/pack.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; State = 'pending' }
        @{ Path = 'tools/addons/dotnet/validate.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; State = 'pending' }
        @{ Path = 'tools/addons/dotnet/build.ps1'; Part = 'Build-ManagedPayload'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; State = 'pending' }
        @{ Path = 'tools/addons/dotnet/bindings.ps1'; Decision = 'keep'; Reason = 'Filters the table from the MSBuild generator.' }
        @{ Path = 'tools/addons/dotnet/bindings.proj'; Decision = 'keep'; Reason = 'Drives the MSBuild generator.' }
    )

    Register = @{ Scene = 48; Support = 35; Validation = 45 }

    # Old scenarios to transfer. None is implemented; this records where each goes.
    Scenarios = @(
        @{ Name = 'identity'; Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'; Check = 'R4' }
        @{ Name = 'impairment'; Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'; Check = 'R4' }
        @{ Name = 'rejoin'; Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'; Check = 'R4' }
    )

    # Need built artifacts and the HEAVY slot. tools/tests/consumers-built.ps1; none has run.
    Heavy = @(
        @{ Id = 'exports-built'; State = 'not run' }
        @{ Id = 'startup-catalog'; State = 'not run' }
        @{ Id = 'startup-worker'; State = 'not run' }
        @{ Id = 'adapter-bytes'; State = 'not run' }
    )
}
