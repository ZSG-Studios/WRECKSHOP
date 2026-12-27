# Frozen list for R0: legacy consumers, fixtures, adapters, exports and scenarios.
# Written by hand from the plan and S0-5.md. Today's names live here only, so the
# S0-3 rename changes this file once.
@{
    Version = 1

    Names = @{
        # A tracked or new file outside engine/ that matches this is a consumer.
        Search = 'movement|egp|\bwreck_|sdk/runtimes|sdk/abi|--catalog|check-addon|addon\.toml|addon\.wasm|profile\.toml|experience\.toml|addons/|experiences/'
        # Case-sensitive. Every distinct match outside documents and tools/tests/ must be listed.
        SymbolPattern = '\bwreck_[a-z0-9_]+'
        # The prefix D-15 retired. No source outside documents and tools/tests/ may hold it.
        Retired = '\begp_[a-z0-9_]+'
        Symbol = 'wreck'
        Constant = 'WRECK'
        Type = 'Wreck'
        BundleTag = 'WRKD'
        EntryAssembly = 'Wreck.Addon.dll'
        ManagedNamespace = 'Wreck.Managed'
        # The whole export list of each built module, by profile.
        Exports = @{
            direct = 'memory', 'wreck_buffer', 'wreck_exchange'
            script = 'memory', '_initialize', 'wreck_buffer', 'wreck_load', 'wreck_exchange'
            dotnet = 'memory', '_initialize', 'wreck_buffer', 'wreck_exchange', 'wreck_managed_alloc', 'wreck_managed_load', 'wreck_managed_proof', 'wreck_managed_features', 'wreck_managed_ticks'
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
    Products = 'rust direct', 'c direct', 'cpp direct', 'zig direct', 'odin direct', 'c3 direct', 'assemblyscript direct', 'csharp dotnet addon.wrkd', 'luau luau addon.luac'

    # Literal text each entry point, startup path, export, name and worker vector rests on.
    # Whitespace is ignored. {Symbol}, {Constant}, {Type}, {BundleTag}, {EntryAssembly} and
    # {ManagedNamespace} come from Names.
    Anchors = @(
        @{ What = 'startup path S1, windowed wreckshop'; File = 'game/main.rs'; Text = '.add_plugins((client::platform_services, client::rendering::presentation, simulation,)); app_result(app.run(), "the game")' }
        @{ What = 'startup path S2, --catalog'; File = 'game/main.rs'; Text = '(Some("--catalog"), []) => Ok(Self::Catalog(None)),' }
        @{ What = 'startup path S4, --startup'; File = 'game/main.rs'; Text = '(Some("--startup"), [packages, experience]) => Ok(Self::Startup {' }
        @{ What = 'startup path S3, --check-addon'; File = 'game/runtime/addon-worker/src/main.rs'; Text = 'if flag == "--check-addon" => {' }
        @{ What = 'worker profile names'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'Some("direct") => Profile::Direct, Some("luau") => Profile::Luau, Some("dotnet") => Profile::Dotnet,' }
        @{ What = 'program wreckshop'; File = 'game/Cargo.toml'; Text = 'name = "wreckshop"' }
        @{ What = 'program wreckshop-worker'; File = 'game/runtime/addon-worker/Cargo.toml'; Text = 'name = "wreckshop-worker"' }
        @{ What = 'entry point memory'; File = 'game/runtime/addon-worker/src/guest.rs'; Text = '.get_memory(&mut store, "memory")' }
        @{ What = 'entry point _initialize'; File = 'game/runtime/addon-worker/src/guest.rs'; Text = 'function::<(), ()>(&mut store, instance, "_initialize")?' }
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
        @{ What = 'bundle tag writer'; File = 'tools/addons/dotnet/pack/src/bundle.rs'; Text = 'let mut out = b"{BundleTag}".to_vec();' }
        @{ What = 'entry assembly check'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'strcmp(names[i], "{EntryAssembly}")' }
        @{ What = 'managed namespace lookup'; File = 'sdk/runtimes/dotnet/reactor.c'; Text = 'mono_wasm_assembly_find_class(entry, "{ManagedNamespace}", "Bridge")' }
        @{ What = 'managed namespace'; File = 'sdk/languages/csharp/Bridge.cs'; Text = 'namespace {ManagedNamespace};' }
        @{ What = 'managed wire constants'; File = 'sdk/languages/csharp/Bridge.cs'; Text = 'WireBytes = 48; private const uint AbiVersion = 2; private const uint Move = 1, ReadX = 2, Contact = 4' }
        @{ What = 'shim symbol core_image'; File = 'sdk/runtimes/dotnet/framework.s'; Text = '.globl core_image' }
        @{ What = 'shim symbol copy_passive'; File = 'sdk/runtimes/dotnet/framework.s'; Text = '.globl copy_passive' }
        @{ What = 'shim symbol socket'; File = 'sdk/runtimes/dotnet/network-deny.c'; Text = 'int socket(int domain, int type, int protocol)' }
        @{ What = 'shim table entry'; File = 'tools/addons/dotnet/bindings.ps1'; Text = '$target = if ($name -ceq "SystemNative_GetNonCryptographicallySecureRandomBytes") { "guest_noncrypto_bytes" }' }
        @{ What = 'worker runs the frozen cases'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'let (mut guest, passed) = cases::run(guest)?;' }
        @{ What = 'worker runs the profile'; File = 'game/runtime/addon-worker/src/check.rs'; Text = 'exchanges(runtime.open(&module, profile, &payload)?, profile)?;' }
        @{ What = 'worker vector: signed words'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'const MINUS_1: u32 = 0xFFFF_FFFF; const MINUS_2: u32 = 0xFFFF_FFFE; const MINUS_320: u32 = 0xFFFF_FEC0;' }
        @{ What = 'worker vector: move and contact request'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'accepted("V10", [48, 2, 17, 3, 41, 7, MINUS_320, MINUS_1, 1, 15, 2, 0],' }
        @{ What = 'worker vector: move and contact reply'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = '1, 15, 2, 0], [48, 2, 17, 3, 41, 7, MINUS_1, MINUS_320, 16, 3, 1, 0]),' }
        @{ What = 'worker vector: short exchange'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R33", [48, 2, 7, 3, 107, 7, 750, MINUS_1, 1, 4, 1, 0], 47),' }
        @{ What = 'worker vector: invalid length'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R1", [47, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid version'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R4", [48, 3, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid owner'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R5", [48, 2, 0, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid generation'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R6", [48, 2, 7, 0, 200, 7, 750, MINUS_1, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid sequence'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R7", [48, 2, 7, 3, 0, 7, 750, MINUS_1, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid unknown grant'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R8", [48, 2, 7, 3, 100, 8, 0, 0, 0, 4, 1, 0], 48),' }
        @{ What = 'worker vector: invalid no move grant'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R31", [48, 2, 7, 3, 106, 6, 750, MINUS_1, 1, 4, 1, 0], 48),' }
        @{ What = 'worker vector: invalid no read grant'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R30", [48, 2, 7, 3, 105, 5, 750, MINUS_1, 1, 4, 1, 0], 48),' }
        @{ What = 'worker vector: invalid no contact grant'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R27", [48, 2, 7, 3, 103, 3, 750, MINUS_1, 1, 4, 1, 0], 48),' }
        @{ What = 'worker vector: invalid position'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R10", [48, 2, 7, 3, 200, 7, 9001, MINUS_1, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid movement'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R13", [48, 2, 7, 3, 200, 7, 750, 2, 1, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid contact'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R16", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 2, 15, 2, 0], 48),' }
        @{ What = 'worker vector: invalid overflow'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R17", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, LAST, 2, 0], 48),' }
        @{ What = 'worker vector: invalid hits'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R18", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 16, 0], 48),' }
        @{ What = 'worker vector: invalid reserved'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'refused("R19", [48, 2, 7, 3, 200, 7, 750, MINUS_1, 1, 15, 2, 1], 48),' }
        @{ What = 'worker vector: unsigned limit'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'const LAST: u32 = 0xFFFF_FFFF;' }
        @{ What = 'worker vector: case totals'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'const EXPECTED: Counts = Counts { accepted: 16, refused: 35, recovered: 35, };' }
        @{ What = 'worker vector: no grants'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'accepted("V11", [48, 2, 17, 3, 42, 0, 0, 0, 0, 16, 3, 0], [48, 2, 17, 3, 42, 0, 0, 0, 17, 3, 0, 0]),' }
        @{ What = 'worker vector: resume'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = 'accepted("V12", [48, 2, 17, 3, 43, 3, 9000, 1, 0, 17, 3, 0], [48, 2, 17, 3, 43, 3, 1, 9000, 18, 3, 0, 0]),' }
        @{ What = 'worker vectors: managed counters'; File = 'game/runtime/addon-worker/src/check.rs'; Text = '(Query::Ticks, "{Symbol}_managed_ticks", 51), (Query::Proof, "{Symbol}_managed_proof", 1), (Query::Features, "{Symbol}_managed_features", 0xffff),' }
        @{ What = 'worker reply comparison'; File = 'game/runtime/addon-worker/src/check/cases.rs'; Text = '(guest, Outcome::Reply(reply)) if reply == case.reply => Ok(guest),' }
        @{ What = 'worker refusal keeps the request'; File = 'game/runtime/addon-worker/src/guest.rs'; Text = 'if after[..kept] != before[..kept] { return Err(Fault::AlteredRequest); }' }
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
        @{ Id = 'D06'; Path = 'sdk/languages/csharp/Wreck.Managed.Sdk.csproj'; Disposition = 'rename'; Note = 'C# SDK project; renamed with the prefix.' }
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
        @{ Id = 'D29'; Path = 'game/runtime/addon-worker/src/guest/wasi.rs'; Disposition = 'keep'; Note = 'Imports each fixture runtime gets, by profile.' }
        @{ Id = 'D30'; Path = 'game/shared/addons/mod.rs'; Disposition = 'keep'; Note = 'Addon manifest and profile schema.' }
        @{ Id = 'D31'; Path = 'game/shared/experiences/mod.rs'; Disposition = 'keep'; Note = 'Experience and realm profile schema.' }
        @{ Id = 'D32'; Path = 'game/shared/gamemodes/mod.rs'; Disposition = 'keep'; Note = 'Game mode schema.' }
        @{ Id = 'D33'; Path = 'tools/tests/register.psd1'; Disposition = 'keep'; Note = 'Frozen register rows.' }
        @{ Id = 'D42'; Path = 'Cargo.toml'; Disposition = 'keep'; Note = 'Workspace members name the packer.' }
        @{ Id = 'D43'; Path = 'tools/addons/dotnet/pack/src/check.rs'; Disposition = 'keep'; Note = 'Packer checks on the built module and bundle.' }
        @{ Id = 'D34'; Path = 'game/runtime/addon-worker/src/check/cases.rs'; Disposition = 'keep'; Note = 'Frozen movement ABI v2 cases, the worker vectors.' }
        @{ Id = 'D35'; Path = 'tools/tests/startup.ps1'; Disposition = 'keep'; Note = 'CORE-00 startup cases name the movement packages.' }
        @{ Id = 'D36'; Path = 'game/runtime/addon-worker/src/guest.rs'; Disposition = 'keep'; Note = 'Guest runtime: opens a guest and calls its exports.' }
        @{ Id = 'D37'; Path = 'game/runtime/addon-worker/src/guest/admission.rs'; Disposition = 'keep'; Note = 'Export lists each profile must have.' }
        @{ Id = 'D38'; Path = 'game/runtime/addon-worker/src/check/faults.rs'; Disposition = 'keep'; Note = 'Guest fault tests under the public export names.' }
        @{ Id = 'D39'; Path = 'game/runtime/addon-worker/src/unwind.rs'; Disposition = 'keep'; Note = 'Contains host panics raised during a guest call.' }
        @{ Id = 'D40'; Path = 'game/runtime/addon-worker/src/check/checkpoint.rs'; Disposition = 'keep'; Note = 'Checkpoint case K1 runs the movement guests.' }
        @{ Id = 'D41'; Path = 'game/runtime/addon-worker/tests/cli.rs'; Disposition = 'keep'; Note = 'Worker command tests, the --check-addon entry.' }
        @{ Id = 'D44'; Path = 'tools/tests/target.ps1'; Disposition = 'keep'; Note = 'Windows LLVM target checks name a movement guest.' }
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
        @{ Path = 'tools/addons/dotnet/pack.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; Replacement = 'tools/addons/dotnet/pack'; State = 'replaced' }
        @{ Path = 'tools/addons/dotnet/validate.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'validator-refuses'; Replacement = 'tools/addons/dotnet/pack'; State = 'replaced' }
        @{ Path = 'tools/addons/dotnet/build.ps1'; Part = 'Build-ManagedPayload'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; Replacement = 'tools/addons/dotnet/pack'; State = 'replaced' }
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
    Reference = @{ 'dotnet.wasm' = ''; 'addon.wrkd' = '' }
}
