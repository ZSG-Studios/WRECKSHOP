# Frozen list for R0: legacy consumers, fixtures, adapters, exports and scenarios.
# Written by hand from the plan and S0-5.md. Today's names live here only, so the
# S0-3 rename changes this file once.
@{
    Version = 1

    Names = @{
        # A tracked or new file outside engine/ that matches this is a consumer.
        Search = 'movement|egp|sdk/runtimes|sdk/abi|--catalog|check-addon|addon\.toml|addon\.wasm|profile\.toml|experience\.toml|addons/|experiences/'
        # Case-sensitive. Every distinct match outside documents and tools/tests/ must be listed.
        SymbolPattern = '\begp_[a-z0-9_]+'
        Symbol = 'egp'
        Constant = 'EGP'
        Type = 'Egp'
        BundleTag = 'EGPD'
        EntryAssembly = 'Egp.Addon.dll'
        ManagedNamespace = 'Egp.Managed'
        # The whole export list of each built module, by profile.
        Exports = @{
            direct = 'memory', 'egp_buffer', 'egp_exchange'
            script = 'memory', '_initialize', 'egp_buffer', 'egp_load', 'egp_exchange'
            dotnet = 'memory', '_initialize', 'egp_buffer', 'egp_exchange', 'egp_managed_alloc', 'egp_managed_load', 'egp_managed_proof', 'egp_managed_features', 'egp_managed_ticks'
        }
    }

    # sdk/abi/abi.h
    Constants = 'ABI_VERSION=2', 'MOVE=1', 'READ_X=2', 'CONTACT=4', 'ALL=7', 'CAPACITY=64'
    # Methods the .NET shim resolves by name: name, parameter count, return type.
    Bridge = 'Bind 1 int', 'Exchange 1 void', 'Proof 0 int', 'Features 0 int', 'Ticks 0 int'
    # WASI imports the worker supplies. Each profile adds to the one before it.
    Wasi = @{
        luau = 'clock_time_get', 'fd_close', 'fd_seek', 'fd_write', 'fd_fdstat_get'
        dotnet = 'environ_get', 'environ_sizes_get', 'clock_res_get', 'fd_fdstat_set_flags', 'fd_filestat_get', 'fd_prestat_get', 'fd_tell', 'fd_prestat_dir_name', 'path_unlink_file', 'fd_filestat_set_size', 'fd_pread', 'fd_read', 'path_filestat_get', 'path_open', 'path_readlink', 'poll_oneoff', 'proc_exit'
    }
    # Guest products: language, profile and payload file. A direct payload is addon.wasm.
    Products = 'rust direct', 'c direct', 'cpp direct', 'zig direct', 'odin direct', 'c3 direct', 'assemblyscript direct', 'csharp dotnet addon.egpnet', 'luau luau addon.luac'

    # Literal text each entry point, startup path, export, name and worker vector rests on.
    # Whitespace is ignored. {Symbol}, {Constant}, {Type}, {BundleTag}, {EntryAssembly} and
    # {ManagedNamespace} come from Names.
    Anchors = @(
        @{ What = 'startup path S1, windowed wreckshop'; File = 'game/main.rs'; Text = '.add_plugins((client::platform_services,client::rendering::presentation,simulation,)).run();' }
        @{ What = 'startup path S2, --catalog'; File = 'game/main.rs'; Text = 'Some(std::ffi::OsStr::new("--catalog"))' }
        @{ What = 'startup path S3, --check-addon'; File = 'game/runtime/addon-worker/src/main.rs'; Text = 'if flag == "--check-addon" => {' }
        @{ What = 'worker profile names'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'Some("direct") => Profile::Direct, Some("luau") => Profile::Luau, Some("dotnet") => Profile::Dotnet,' }
        @{ What = 'program wreckshop'; File = 'game/Cargo.toml'; Text = 'name = "wreckshop"' }
        @{ What = 'program wreckshop-worker'; File = 'game/runtime/addon-worker/Cargo.toml'; Text = 'name = "wreckshop-worker"' }
        @{ What = 'entry point memory'; File = 'game/runtime/addon-worker/src/check.rs'; Text = '.get_memory(&mut store, "memory")' }
        @{ What = 'entry point _initialize'; File = 'game/runtime/addon-worker/src/check.rs'; Text = '.get_typed_func::<(), ()>(&mut store, "_initialize")' }
        @{ What = 'script runtime export flags'; File = 'tools/addons/scripts.ps1'; Text = '-Wl,--export={Symbol}_buffer,--export={Symbol}_load,--export={Symbol}_exchange' }
        @{ What = 'C and C++ export flags'; File = 'tools/addons/direct.ps1'; Text = '--export-memory,--export={Symbol}_buffer,--export={Symbol}_exchange' }
        @{ What = 'Zig export flags'; File = 'tools/addons/direct.ps1'; Text = "'--export={Symbol}_buffer', '--export={Symbol}_exchange'" }
        @{ What = 'C3 export flags'; File = 'tools/addons/direct.ps1'; Text = "'-z', '--export={Symbol}_buffer', '-z', '--export={Symbol}_exchange'" }
        @{ What = 'shim export managed_alloc'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_managed_alloc)' }
        @{ What = 'shim export managed_load'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_managed_load)' }
        @{ What = 'shim export buffer'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_buffer)' }
        @{ What = 'shim export managed_proof'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_managed_proof)' }
        @{ What = 'shim export managed_features'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_managed_features)' }
        @{ What = 'shim export managed_ticks'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_managed_ticks)' }
        @{ What = 'shim export exchange'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'API({Symbol}_exchange)' }
        @{ What = 'script reactor build'; File = 'tools/addons/scripts.ps1'; Text = "'--target=wasm32-wasip1', '-mexec-model=reactor'" }
        @{ What = 'Luau entry contract'; File = 'addons/luau/movement/shared/src/addon.luau'; Text = 'return function(data)' }
        @{ What = 'bundle tag check'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'memcmp(payload, "{BundleTag}", 4)' }
        @{ What = 'bundle tag writer'; File = 'tools/addons/dotnet/build.ps1'; Text = "GetBytes('{BundleTag}')" }
        @{ What = 'entry assembly check'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'strcmp(names[i], "{EntryAssembly}")' }
        @{ What = 'managed namespace lookup'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'mono_wasm_assembly_find_class(entry, "{ManagedNamespace}", "Bridge")' }
        @{ What = 'managed namespace'; File = 'sdk/languages/csharp/Bridge.cs'; Text = 'namespace {ManagedNamespace};' }
        @{ What = 'managed wire constants'; File = 'sdk/languages/csharp/Bridge.cs'; Text = 'WireBytes = 48; private const uint AbiVersion = 2; private const uint Move = 1, ReadX = 2, Contact = 4' }
        @{ What = 'shim symbol core_image'; File = 'sdk/runtimes/dotnet/framework.s'; Text = '.globl core_image' }
        @{ What = 'shim symbol copy_passive'; File = 'sdk/runtimes/dotnet/framework.s'; Text = '.globl copy_passive' }
        @{ What = 'shim symbol socket'; File = 'sdk/runtimes/dotnet/network-deny.c'; Text = 'int socket(int domain, int type, int protocol)' }
        @{ What = 'shim table entry'; File = 'tools/addons/dotnet/bindings.ps1'; Text = '$target = if ($name -ceq "SystemNative_GetNonCryptographicallySecureRandomBytes") { "guest_noncrypto_bytes" }' }
        @{ What = 'worker vector: move and contact request'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'let x = (-320i32) as u32; let neg = (-1i32) as u32; let request = [48, 2, 17, 3, 41, 7, x, neg, 1, 15, 2, 0];' }
        @{ What = 'worker vector: move and contact reply'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'let reply = [48, 2, 17, 3, 41, 7, neg, x, 16, 3, 1, 0];' }
        @{ What = 'worker vector: short exchange'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'self.check("short exchange", request, 47, None)?;' }
        @{ What = 'worker vectors: invalid words'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'for (name, word, invalid) in [("length", 0, 47),("version", 1, 3),("owner", 2, 0),("generation", 3, 0),("sequence", 4, 0),("unknown grant", 5, 8),("no move grant", 5, 6),("no read grant", 5, 5),("no contact grant", 5, 3),("position", 6, 9001),("movement", 7, 2),("contact", 8, 2),("overflow", 9, u32::MAX),("hits", 10, 16),("reserved", 11, 1),] { let mut bad = request; bad[word] = invalid; self.check(name, bad, 48, None)?;' }
        @{ What = 'worker vector: no grants'; File = 'game/runtime/addon-worker/src/check.rs'; Text = '"no grants", [48, 2, 17, 3, 42, 0, 0, 0, 0, 16, 3, 0], 48, Some([48, 2, 17, 3, 42, 0, 0, 0, 17, 3, 0, 0]),' }
        @{ What = 'worker vector: resume'; File = 'game/runtime/addon-worker/src/check.rs'; Text = '"resume", [48, 2, 17, 3, 43, 3, 9000, 1, 0, 17, 3, 0], 48, Some([48, 2, 17, 3, 43, 3, 1, 9000, 18, 3, 0, 0]),' }
        @{ What = 'worker vectors: managed counters'; File = 'game/runtime/addon-worker/src/check.rs'; Text = '("{Symbol}_managed_ticks", 3, 1_000_000), ("{Symbol}_managed_proof", 1, 1_000_000), ("{Symbol}_managed_features", 0xffff, 1_200_000_000),' }
        @{ What = 'worker reply comparison'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'ensure!(actual == reply, "{name}: unexpected reply {actual:?}"); } else { ensure!(written == 0, "{name}: invalid request accepted");' }
    )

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
        @{ Id = 'C14'; Path = 'addons/LICENSE.md'; Disposition = 'keep'; Note = 'Licence of the fixture packages. Package files are owned by their inventory records.' }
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
        @{ Id = 'D28'; Path = 'game/runtime/addon-host/mod.rs'; Disposition = 'migrate'; Note = 'Reads addon.toml, experience and realm profiles and shared/src.' }
        @{ Id = 'D29'; Path = 'game/runtime/addon-worker/src/check/wasi.rs'; Disposition = 'keep'; Note = 'Imports each fixture runtime gets, by profile.' }
        @{ Id = 'D30'; Path = 'game/shared/addons/mod.rs'; Disposition = 'keep'; Note = 'Addon manifest and profile schema.' }
        @{ Id = 'D31'; Path = 'game/shared/experiences/mod.rs'; Disposition = 'keep'; Note = 'Experience and realm profile schema.' }
        @{ Id = 'D32'; Path = 'game/shared/gamemodes/mod.rs'; Disposition = 'keep'; Note = 'Game mode schema.' }
        @{ Id = 'D33'; Path = 'tools/tests/register.psd1'; Disposition = 'keep'; Note = 'Frozen register rows.' }
    )

    # Matches the search but consumes nothing.
    Excluded = @(
        @{ Path = 'website/package-lock.json'; Reason = 'Letters inside a package integrity hash.' }
        @{ Path = 'LICENSE.md'; Reason = 'Names the folders each licence covers.' }
    )

    # Every file in these folders needs a decision: shim (name what it serves), rewrite or keep.
    # consumers.ps1 pins each decision, owner and state, so a change is made in both places.
    AdapterFolders = 'sdk/runtimes', 'tools/addons/dotnet'
    Adapters = @(
        @{ Path = 'sdk/runtimes/luau/adapter.cpp'; Decision = 'shim'; Serves = 'Luau API: lua_cpcall, lua_pcall, luaL_error, luaL_sandbox (C++ exceptions)' }
        @{ Path = 'sdk/runtimes/dotnet/reactor.c'; Decision = 'shim'; Serves = 'Mono embedding API: MONO_ENTER_GC_UNSAFE, driver.h' }
        @{ Path = 'sdk/runtimes/dotnet/defer.h'; Decision = 'shim'; Serves = 'Mono API: mono_install_assembly_preload_hook, mono_image_open_from_data_with_name' }
        @{ Path = 'sdk/runtimes/dotnet/framework.s'; Decision = 'shim'; Serves = 'Native build symbols core_image (CoreLib bytes) and copy_passive (replaced by the packer)' }
        @{ Path = 'sdk/runtimes/dotnet/network-deny.c'; Decision = 'shim'; Serves = 'Native build symbol socket, which libSystem.Native links against' }
        @{ Path = 'sdk/runtimes/dotnet/noncrypto.h'; Decision = 'shim'; Serves = 'Generated pinvoke table entry SystemNative_GetNonCryptographicallySecureRandomBytes' }
        # State: pending (old file present), replaced (old gone, closing check open) or
        # done (needs Result, a current passing receipt).
        @{ Path = 'tools/addons/dotnet/pack.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; Replacement = 'tools/addons/dotnet/pack'; State = 'pending' }
        @{ Path = 'tools/addons/dotnet/validate.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'validator-refuses'; Replacement = 'tools/addons/dotnet/pack'; State = 'pending' }
        @{ Path = 'tools/addons/dotnet/build.ps1'; Part = 'Build-ManagedPayload'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; Replacement = 'tools/addons/dotnet/pack'; State = 'pending' }
        @{ Path = 'tools/addons/dotnet/bindings.ps1'; Decision = 'keep'; Reason = 'Filters the table from the MSBuild generator.' }
        @{ Path = 'tools/addons/dotnet/bindings.proj'; Decision = 'keep'; Reason = 'Drives the MSBuild generator.' }
    )


    # Old scenarios to transfer. None is implemented; this records where each goes.
    Scenarios = @(
        @{ Name = 'identity'; Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'; Check = 'R4' }
        @{ Name = 'impairment'; Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'; Check = 'R4' }
        @{ Name = 'rejoin'; Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'; Check = 'R4' }
    )

    # Need built artifacts and the HEAVY slot: the consumers-built command. State is 'not run'
    # or 'passed', and 'passed' needs Result, a current passing receipt.
    Heavy = @(
        @{ Id = 'artifacts-current'; State = 'not run' }
        @{ Id = 'exports-built'; State = 'not run' }
        @{ Id = 'no-build-paths'; State = 'not run' }
        @{ Id = 'startup-catalog'; State = 'not run' }
        @{ Id = 'startup-worker'; State = 'not run' }
        @{ Id = 'adapter-bytes'; State = 'not run' }
        @{ Id = 'validator-refuses'; State = 'not run' }
    )
    # R0 keeps the inherited archive apart and its comparisons out of what ships. Git must ignore
    # each Ignored folder and track nothing in it. Deliverables never hold a comparison.
    Kept = @{
        Ignored = 'old', '.data'
        Archive = 'old/'
        Comparisons = 'tools/tests/', '.data/testing/workspace/consumers/', '.data/validation/workspace/consumers-built/'
        Deliverables = 'addons/', 'experiences/', 'game/', 'sdk/'
    }
    # Damaged copies of the built dotnet.wasm that the new validator must refuse, with a word its
    # message must hold. Rename swaps one name for another of equal length.
    BadModules = @(
        @{ Id = 'wrong-magic'; Offset = 1; Message = 'not a core Wasm module' }
        @{ Id = 'truncated'; Drop = 1; Message = 'invalid module' }
        @{ Id = 'framework-byte'; FromEnd = 1000000; Message = 'framework segment' }
        @{ Id = 'export-renamed'; Old = '{Symbol}_managed_ticks'; New = '{Symbol}_managed_tocks'; Message = '{Symbol}_managed_tocks' }
        @{ Id = 'memory-renamed'; Old = 'memory'; New = 'memorz'; Message = 'memorz' }
        @{ Id = 'import-renamed'; Old = 'proc_exit'; New = 'proc_exix'; Message = 'proc_exix' }
        @{ Id = 'import-module'; Old = 'wasi_snapshot_preview1'; New = 'wasi_snapshot_preview9'; Message = 'wasi_snapshot_preview9' }
    )
    # SHA-256 of the old packer's output, recorded before it is removed. Empty until then.
    Reference = @{ 'dotnet.wasm' = ''; 'addon.egpnet' = '' }
}
