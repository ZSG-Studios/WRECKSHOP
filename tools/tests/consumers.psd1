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
        @{ What = 'startup path S1, windowed wreckshop'; File = 'game/main.rs'; Text = 'Launch::Local => { runtime::selection::resolve("blank")?; client::run_blank() }' }
        @{ What = 'client presentation'; File = 'game/client/mod.rs'; Text = 'let presentation: fn(&mut App) = if frame_control { rendering::frame_control_presentation } else { rendering::presentation }; let mut app = App::new(); app.add_plugins((platform_services, presentation, networking::register));' }
        @{ What = 'client event loop'; File = 'game/client/mod.rs'; Text = 'crate::app_result(app.run(), "the game")' }
        @{ What = 'startup path S2, --catalog'; File = 'game/runtime/launch/mod.rs'; Text = '(Some("--catalog"), []) => Ok(Self::Catalog(None)),' }
        @{ What = 'startup path S4, --startup'; File = 'game/runtime/launch/mod.rs'; Text = '(Some("--startup"), [packages, experience]) => Ok(Self::Startup {' }
        @{ What = 'live server arguments'; File = 'game/runtime/launch/mod.rs'; Text = '(Some("--host"), [experience, bind, session_dir]) => {' }
        @{ What = 'live client arguments'; File = 'game/runtime/launch/mod.rs'; Text = '(Some("--join"), [experience, server, connection_file, tail @ ..]) => {' }
        @{ What = 'live server dispatch'; File = 'game/main.rs'; Text = 'Launch::Host(config) => server::run(config),' }
        @{ What = 'live client dispatch'; File = 'game/main.rs'; Text = 'Launch::Join(config) => { runtime::selection::resolve("blank")?; client::run(config) }' }
        @{ What = 'live worker entry'; File = 'game/runtime/addon-worker/src/main.rs'; Text = 'Some((flag, [])) if flag == "--live" => live::run().map_err(Into::into),' }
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
        @{ Id = 'D20'; Path = 'CLAUDE.md'; Disposition = 'keep'; Note = 'Claude Code entry point imports the shared WRECKSHOP guide.' }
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
        @{ Id = 'D45'; Path = 'tools/workspace.ps1'; Disposition = 'keep'; Note = 'Validation slots accept check-addon and its addon subject.'; Holds = 'check-addon' }
        @{ Id = 'D46'; Path = 'game/runtime/launch/mod.rs'; Disposition = 'keep'; Note = 'Parses catalog, startup and live role arguments.' }
        @{ Id = 'D47'; Path = 'game/runtime/selection.rs'; Disposition = 'keep'; Note = 'Resolves movement profiles and the direct Rust module.' }
        @{ Id = 'D48'; Path = 'game/client/mod.rs'; Disposition = 'keep'; Note = 'Starts the blank client or joins the movement session.' }
        @{ Id = 'D49'; Path = 'game/client/play/mod.rs'; Disposition = 'keep'; Note = 'Tracks the movement screen and its presentation state.' }
        @{ Id = 'D50'; Path = 'game/client/play/input.rs'; Disposition = 'keep'; Note = 'Maps client input for the selected movement session.' }
        @{ Id = 'D51'; Path = 'game/client/play/session.rs'; Disposition = 'keep'; Note = 'Shows the confirmed movement state.' }
        @{ Id = 'D52'; Path = 'game/client/rendering/hud.rs'; Disposition = 'keep'; Note = 'Presents movement cues in the HUD.' }
        @{ Id = 'D53'; Path = 'game/client/rendering/lane.rs'; Disposition = 'keep'; Note = 'Draws the movement lane.' }
        @{ Id = 'D54'; Path = 'game/server/mod.rs'; Disposition = 'keep'; Note = 'Selects the movement project for hosting.' }
        @{ Id = 'D55'; Path = 'game/server/authority/mod.rs'; Disposition = 'keep'; Note = 'Names the movement field in server policy.' }
        @{ Id = 'D56'; Path = 'game/server/live/mod.rs'; Disposition = 'keep'; Note = 'Prepares the selected movement instance.' }
        @{ Id = 'D57'; Path = 'game/server/live/worker.rs'; Disposition = 'keep'; Note = 'Submits movement requests to the worker.' }
        @{ Id = 'D58'; Path = 'game/shared/networking/replication.rs'; Disposition = 'keep'; Note = 'Records confirmed movement updates.' }
        @{ Id = 'D59'; Path = 'game/shared/networking/transport.rs'; Disposition = 'keep'; Note = 'Identifies the movement protocol.' }
        @{ Id = 'D60'; Path = 'game/shared/physics/lane.rs'; Disposition = 'keep'; Note = 'Restores contact state before movement.' }
        @{ Id = 'D61'; Path = 'tools/linux/README.md'; Disposition = 'keep'; Note = 'Documents the headless movement fixture.' }
        @{ Id = 'D62'; Path = 'tools/live/roles.ps1'; Disposition = 'keep'; Note = 'Documents the role build relationship to check-addon.' }
        @{ Id = 'D63'; Path = 'tools/live/scenarios/README.md'; Disposition = 'keep'; Note = 'Describes the movement multiplayer run.' }
        @{ Id = 'D64'; Path = 'tools/live/scenarios/first-playable.psd1'; Disposition = 'keep'; Note = 'Declares the movement session scenario.' }
        @{ Id = 'D65'; Path = 'tools/live/session.ps1'; Disposition = 'keep'; Note = 'Checks the requested movement scenario.' }
        @{ Id = 'D66'; Path = 'tools/live/stage.ps1'; Disposition = 'keep'; Note = 'Stages the movement multiplayer inputs.' }
        @{ Id = 'D67'; Path = 'tools/tests/multiplayer/compare-cases.ps1'; Disposition = 'keep'; Note = 'Exercises the denied movement observation.' }
        @{ Id = 'D68'; Path = 'tools/tests/multiplayer/expected.psd1'; Disposition = 'keep'; Note = 'Freezes movement outcomes for both recipients.' }
        @{ Id = 'D69'; Path = 'tools/tests/multiplayer/movement-vectors.psd1'; Disposition = 'keep'; Note = 'Defines independent movement and ownership observations.' }
        @{ Id = 'D70'; Path = 'game/server/authority/tests.rs'; Disposition = 'keep'; Note = 'Server tests reference movement.' }
        @{ Id = 'D71'; Path = 'game/client/rendering/observation.rs'; Disposition = 'keep'; Note = 'Reports movement screen state and cues.' }
        @{ Id = 'D72'; Path = 'tools/live/scenarios/plan.ps1'; Disposition = 'keep'; Note = 'Validates the movement scenario and host sequence.' }
        @{ Id = 'D73'; Path = 'tools/tests/multiplayer/session-gates.psd1'; Disposition = 'keep'; Note = 'Requires the blank and movement sessions on the same binaries.' }
        @{ Id = 'D74'; Path = 'game/client/play/leave.rs'; Disposition = 'keep'; Note = 'Displays movement session exit status.' }
        @{ Id = 'D75'; Path = 'game/runtime/bindings/live/tests.rs'; Disposition = 'keep'; Note = 'Checks movement exchange vectors and stream boundaries.' }
        @{ Id = 'D76'; Path = 'game/client/rendering/screenshot.rs'; Disposition = 'keep'; Note = 'Tracks screenshots of the movement screen.' }
        @{ Id = 'D77'; Path = 'game/server/authority/controls.rs'; Disposition = 'keep'; Note = 'Server controls reference movement.' }
        @{ Id = 'D78'; Path = 'game/server/authority/edges.rs'; Disposition = 'keep'; Note = 'Server authority integration references movement.' }
        @{ Id = 'D79'; Path = 'game/shared/networking/version.rs'; Disposition = 'keep'; Note = 'Identifies the selected movement project across installations.' }
        @{ Id = 'D80'; Path = 'tools/linux/cpu.ps1'; Disposition = 'keep'; Note = 'Locates the Rust movement module for Linux CPU checks.' }
        @{ Id = 'D81'; Path = 'tools/live/connection.ps1'; Disposition = 'keep'; Note = 'Prepares the movement session configuration.' }
        @{ Id = 'D82'; Path = 'tools/live/pins.ps1'; Disposition = 'keep'; Note = 'Identifies movement package definitions for the live run.' }
        @{ Id = 'D83'; Path = 'tools/live/scenarios/rejoin-variants.psd1'; Disposition = 'keep'; Note = 'Declares movement rejoin scenarios.' }
        @{ Id = 'D84'; Path = 'tools/live/scenarios/rejoin.ps1'; Disposition = 'keep'; Note = 'Checks which movement request settled after rejoin.' }
        @{ Id = 'D85'; Path = 'tools/live/session/early-movement.ps1'; Disposition = 'keep'; Note = 'Selects the early movement plan.' }
        @{ Id = 'D86'; Path = 'tools/live/session/observations.ps1'; Disposition = 'keep'; Note = 'Collects movement observations during the session.' }
        @{ Id = 'D87'; Path = 'tools/live/session/processes.ps1'; Disposition = 'keep'; Note = 'Names the expected blank and movement frames.' }
        @{ Id = 'D88'; Path = 'tools/live/session/replacement.ps1'; Disposition = 'keep'; Note = 'Reads movement frame observations for a replacement client.' }
        @{ Id = 'D89'; Path = 'tools/live/trace.ps1'; Disposition = 'keep'; Note = 'Reads the movement phase from client traces.' }
        @{ Id = 'D90'; Path = 'tools/tests/multiplayer/frames.ps1'; Disposition = 'keep'; Note = 'Checks frames for the movement multiplayer subject.' }
        @{ Id = 'D91'; Path = 'tools/tests/multiplayer/pins-cases.ps1'; Disposition = 'keep'; Note = 'Exercises input identity against movement run fixtures.' }
        @{ Id = 'D92'; Path = 'tools/tests/multiplayer/rejoin-cases.ps1'; Disposition = 'keep'; Note = 'Exercises movement rejoin outcomes.' }
        @{ Id = 'D93'; Path = 'tools/tests/multiplayer/replacement-cases.ps1'; Disposition = 'keep'; Note = 'Supplies replacement client movement frame fixtures.' }
        @{ Id = 'D94'; Path = 'tools/tests/multiplayer/trace-cases.ps1'; Disposition = 'keep'; Note = 'Supplies movement phase trace fixtures.' }
        @{ Id = 'D95'; Path = 'tools/live/session/evidence.ps1'; Disposition = 'keep'; Note = 'Links committed movement to the fresh worker reply after recovery.' }
        @{ Id = 'D96'; Path = 'tools/live/session/protocol-run.ps1'; Disposition = 'keep'; Note = 'Requires an observed movement sample before the second client starts.' }
        @{ Id = 'D97'; Path = 'tools/live/session/protocol.ps1'; Disposition = 'keep'; Note = 'Checks movement project and protocol startup records.' }
        @{ Id = 'D98'; Path = 'game/client/play/capture.rs'; Disposition = 'keep'; Note = 'Gates frame control on the movement client.' }
        @{ Id = 'D99'; Path = 'game/server/simulation/mod.rs'; Disposition = 'keep'; Note = 'Selects movement in the simulation fixture.' }
        @{ Id = 'D100'; Path = 'tools/live/session/lane-limit.ps1'; Disposition = 'keep'; Note = 'Checks the movement multiplayer subject for lane limits.' }
        @{ Id = 'D101'; Path = 'tools/live/session/offline-local.ps1'; Disposition = 'keep'; Note = 'Checks the movement scenario for offline local play.' }
        @{ Id = 'D102'; Path = 'game/client/rendering/mod.rs'; Disposition = 'keep'; Note = 'Selects the supervised Movement frame-control presentation.' }
        @{ Id = 'D103'; Path = 'tools/live/session/native-before-expiry.ps1'; Disposition = 'keep'; Note = 'Checks exact native timing evidence for movement rejoin.' }
        @{ Id = 'D104'; Path = 'tools/live/scenarios/rejoin-receipt.ps1'; Disposition = 'keep'; Note = 'Checks closed receipts for movement rejoin.' }
        @{ Id = 'D105'; Path = 'tools/live/scenarios/rejoin-lifecycle.ps1'; Disposition = 'keep'; Note = 'Checks process and movement presentation order for rejoin.' }
        @{ Id = 'D106'; Path = 'game/runtime/launch/contact_denial_startup.rs'; Disposition = 'keep'; Note = 'Defines native startup for the selected movement contact fixture.' }
        @{ Id = 'D107'; Path = 'game/runtime/launch/gameplay_entry.rs'; Disposition = 'keep'; Note = 'Selects the native gameplay entry for the movement fixture.' }
        @{ Id = 'D108'; Path = 'game/runtime/launch/gameplay_files.rs'; Disposition = 'keep'; Note = 'Names movement gameplay files consumed by native launch.' }
        @{ Id = 'D109'; Path = 'game/runtime/launch/h11_startup.rs'; Disposition = 'keep'; Note = 'Defines the native startup contract for the original H11 movement exercise.' }
        @{ Id = 'D110'; Path = 'game/runtime/launch/ordinary_full_fixture.rs'; Disposition = 'keep'; Note = 'Defines the ordinary Full fixture for movement presentation.' }
        @{ Id = 'D111'; Path = 'game/runtime/launch/ordinary_full_startup.rs'; Disposition = 'keep'; Note = 'Reads ordinary Full movement startup inputs.' }
        @{ Id = 'D112'; Path = 'game/server/authority/trial_observer_tests.rs'; Disposition = 'keep'; Note = 'Exercises the movement trial observer at the authority boundary.' }
        @{ Id = 'D113'; Path = 'game/server/live/timing.rs'; Disposition = 'keep'; Note = 'Records server timing for the movement exercise.' }
        @{ Id = 'D114'; Path = 'game/server/live/trial_fixture.rs'; Disposition = 'keep'; Note = 'Defines the server movement trial fixture.' }
        @{ Id = 'D115'; Path = 'game/server/simulation/solve_probe.rs'; Disposition = 'keep'; Note = 'Records solves for the movement exercise.' }
        @{ Id = 'D116'; Path = 'game/shared/trial/mod.rs'; Disposition = 'keep'; Note = 'Defines the shared gameplay trial for the movement fixture.' }
        @{ Id = 'D117'; Path = 'tools/live/gameplay/checkpoints/compare.ps1'; Disposition = 'keep'; Note = 'Compares confirmed checkpoints for the movement trial.' }
        @{ Id = 'D118'; Path = 'tools/live/gameplay/tests/baselines.ps1'; Disposition = 'keep'; Note = 'Supplies baseline samples for the movement trial checks.' }
        @{ Id = 'D119'; Path = 'tools/live/gameplay/worker-observations/projection.ps1'; Disposition = 'keep'; Note = 'Projects worker observations for the movement trial.' }
        @{ Id = 'D120'; Path = 'tools/live/scenarios/contact-denial-fixture.ps1'; Disposition = 'keep'; Note = 'Defines the selected movement fixture for the contact-denial scenario.' }
        @{ Id = 'D121'; Path = 'tools/live/scenarios/contact-denial.ps1'; Disposition = 'keep'; Note = 'Defines contact-denial scenario inputs for the movement fixture.' }
        @{ Id = 'D122'; Path = 'tools/live/scenarios/d29-map.psd1'; Disposition = 'keep'; Note = 'Declares the separate Full display and addon denial map for movement.' }
        @{ Id = 'D123'; Path = 'tools/live/scenarios/d29-plan.ps1'; Disposition = 'keep'; Note = 'Materializes the public D29 movement plans.' }
        @{ Id = 'D124'; Path = 'tools/live/scenarios/full-display.ps1'; Disposition = 'keep'; Note = 'Defines the separate Full movement display exercise.' }
        @{ Id = 'D125'; Path = 'tools/live/scenarios/supplemental-gameplay.ps1'; Disposition = 'keep'; Note = 'Defines the supplemental gameplay movement profiles.' }
        @{ Id = 'D126'; Path = 'tools/live/session/contact-denial-observed-route.ps1'; Disposition = 'keep'; Note = 'Binds the observed contact-denial route to the movement fixture.' }
        @{ Id = 'D127'; Path = 'tools/live/session/contact-denial-selection.ps1'; Disposition = 'keep'; Note = 'Selects the declared movement contact-denial fixture.' }
        @{ Id = 'D128'; Path = 'tools/live/session/d29-control-exercise.ps1'; Disposition = 'keep'; Note = 'Names the movement run inputs for the D29 exercise.' }
        @{ Id = 'D129'; Path = 'tools/live/session/full-display-review.ps1'; Disposition = 'keep'; Note = 'Reviews native display or addon-denial observations for the movement run.' }
        @{ Id = 'D130'; Path = 'tools/live/session/full-plan.ps1'; Disposition = 'keep'; Note = 'Checks the independently supplied plan against the Full movement scenario.' }
        @{ Id = 'D131'; Path = 'tools/live/session/managed-trial-observers.ps1'; Disposition = 'keep'; Note = 'Reads the managed movement trial observations.' }
        @{ Id = 'D132'; Path = 'tools/live/session/offline-local-evidence.ps1'; Disposition = 'keep'; Note = 'Compares ordinary offline movement effects and observations.' }
        @{ Id = 'D133'; Path = 'tools/live/session/ordinary-full-data-owner.ps1'; Disposition = 'keep'; Note = 'Owns the ordinary Full movement fixture data handoff.' }
        @{ Id = 'D134'; Path = 'tools/live/session/private/full-data-scope.cs'; Disposition = 'keep'; Note = 'Names the Full movement fixture data scope.' }
        @{ Id = 'D135'; Path = 'tools/live/session/trial-application-plan.ps1'; Disposition = 'keep'; Note = 'Materializes trial actions for the movement fixture.' }
        @{ Id = 'D136'; Path = 'tools/live/session/trial-handoff.ps1'; Disposition = 'keep'; Note = 'Carries the reviewed movement trial handoff.' }
        @{ Id = 'D137'; Path = 'tools/tests/multiplayer/contact-denial/presenter-cases.ps1'; Disposition = 'keep'; Note = 'Exercises ordered movement presentation in the contact fixture.' }
        @{ Id = 'D138'; Path = 'tools/tests/multiplayer/d29-projection-cases.ps1'; Disposition = 'keep'; Note = 'Checks the separate Full display and addon denial movement projections.' }
        @{ Id = 'D139'; Path = 'tools/tests/multiplayer/full-plan-cases.ps1'; Disposition = 'keep'; Note = 'Checks independently supplied Full movement plans.' }
        @{ Id = 'D140'; Path = 'tools/tests/multiplayer/h11-functional-cases.ps1'; Disposition = 'keep'; Note = 'Checks the H11 movement evidence reader.' }
        @{ Id = 'D141'; Path = 'tools/tests/multiplayer/runner-cases.ps1'; Disposition = 'keep'; Note = 'Exercises the registered movement fixture runners.' }
        @{ Id = 'D142'; Path = 'tools/tests/multiplayer/supplemental-gameplay-vectors.psd1'; Disposition = 'keep'; Note = 'Declares supplemental gameplay movement inputs and expected values.' }
        @{ Id = 'D143'; Path = 'tools/tests/multiplayer/trial-closure-cases.ps1'; Disposition = 'keep'; Note = 'Checks closed movement trial receipts.' }
        @{ Id = 'D144'; Path = 'tools/tests/abi.ps1'; Disposition = 'keep'; Note = 'Checks the movement v2 suite and guest module and payload identities.' }
        @{ Id = 'D145'; Path = 'game/client/rendering/late_frames.rs'; Disposition = 'keep'; Note = 'Records the EarlyMovement render boundary.' }
        @{ Id = 'D146'; Path = 'tools/addons/dotnet/pack/src/tests/check/refuses_a_missing_export.rs'; Disposition = 'keep'; Note = 'Checks the managed tick export.' }
        @{ Id = 'D147'; Path = 'tools/addons/dotnet/pack/src/tests/check/refuses_a_wrong_export_signature.rs'; Disposition = 'keep'; Note = 'Checks the buffer export signature.' }
        @{ Id = 'D148'; Path = 'tools/live/h11-functional.ps1'; Disposition = 'keep'; Note = 'Reads the Movement frame identity for H11.' }
        @{ Id = 'D149'; Path = 'tools/tests/multiplayer/compare.ps1'; Disposition = 'keep'; Note = 'Ranks the movement denial.' }
        @{ Id = 'D150'; Path = 'tools/tests/multiplayer/fixture-slot.ps1'; Disposition = 'keep'; Note = 'Pins the early movement observation code.' }
        @{ Id = 'D151'; Path = 'tools/tests/suites/build-cache/cases/guest-tool-failure.ps1'; Disposition = 'keep'; Note = 'Exercises build-cache fixture references.' }
        @{ Id = 'D152'; Path = 'tools/tests/suites/build-cache/cases/managed-packer-inputs.ps1'; Disposition = 'keep'; Note = 'Exercises build-cache fixture references.' }
        @{ Id = 'D153'; Path = 'tools/tests/suites/build-cache/cases/runtime-rename.ps1'; Disposition = 'keep'; Note = 'Exercises build-cache fixture references.' }
        @{ Id = 'D154'; Path = 'tools/tests/suites/build-cache/cases/steam-catalog.ps1'; Disposition = 'keep'; Note = 'Exercises build-cache fixture references.' }
        @{ Id = 'D155'; Path = 'tools/tests/suites/build-cache/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-cache.' }
        @{ Id = 'D156'; Path = 'tools/tests/suites/build-cache/run.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-cache.' }
        @{ Id = 'D157'; Path = 'tools/tests/suites/build-consumers-built/cases/artifacts-current.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers-built fixture references.' }
        @{ Id = 'D158'; Path = 'tools/tests/suites/build-consumers-built/cases/exports-built.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers-built fixture references.' }
        @{ Id = 'D159'; Path = 'tools/tests/suites/build-consumers-built/cases/startup-catalog.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers-built fixture references.' }
        @{ Id = 'D160'; Path = 'tools/tests/suites/build-consumers-built/cases/startup-worker.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers-built fixture references.' }
        @{ Id = 'D161'; Path = 'tools/tests/suites/build-consumers-built/cases/validator-refuses.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers-built fixture references.' }
        @{ Id = 'D162'; Path = 'tools/tests/suites/build-consumers-built/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-consumers-built.' }
        @{ Id = 'D163'; Path = 'tools/tests/suites/build-consumers-built/run.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-consumers-built.' }
        @{ Id = 'D164'; Path = 'tools/tests/suites/build-consumers/cases/adapter-api-empty.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D165'; Path = 'tools/tests/suites/build-consumers/cases/adapter-decision-empty.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D166'; Path = 'tools/tests/suites/build-consumers/cases/adapter-new-file.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D167'; Path = 'tools/tests/suites/build-consumers/cases/adapter-old-kept.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D168'; Path = 'tools/tests/suites/build-consumers/cases/adapter-removed-early.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D169'; Path = 'tools/tests/suites/build-consumers/cases/built-export-extra.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D170'; Path = 'tools/tests/suites/build-consumers/cases/commented-anchor.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D171'; Path = 'tools/tests/suites/build-consumers/cases/consumer-new-file.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D172'; Path = 'tools/tests/suites/build-consumers/cases/export-added.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D173'; Path = 'tools/tests/suites/build-consumers/cases/export-renamed.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D174'; Path = 'tools/tests/suites/build-consumers/cases/fault-01-bundle-tag.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D175'; Path = 'tools/tests/suites/build-consumers/cases/fault-02-managed-names.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D176'; Path = 'tools/tests/suites/build-consumers/cases/fault-03-abi-constant.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D177'; Path = 'tools/tests/suites/build-consumers/cases/fault-04-script-export.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D178'; Path = 'tools/tests/suites/build-consumers/cases/fault-05-worker-flag.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D179'; Path = 'tools/tests/suites/build-consumers/cases/fault-06-generic-consumer.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D180'; Path = 'tools/tests/suites/build-consumers/cases/fault-07-reader-in-addons.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D181'; Path = 'tools/tests/suites/build-consumers/cases/fault-10-rewrite-kept.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D182'; Path = 'tools/tests/suites/build-consumers/cases/fault-11-done-with-readme.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D183'; Path = 'tools/tests/suites/build-consumers/cases/fault-12-rewrite-owner.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D184'; Path = 'tools/tests/suites/build-consumers/cases/fault-14-shim-to-rewrite.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D185'; Path = 'tools/tests/suites/build-consumers/cases/fault-15-bridge-method.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D186'; Path = 'tools/tests/suites/build-consumers/cases/fault-18-unprefixed-export.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D187'; Path = 'tools/tests/suites/build-consumers/cases/fault-19-retired-export.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D188'; Path = 'tools/tests/suites/build-consumers/cases/fault-20-no-memory.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D189'; Path = 'tools/tests/suites/build-consumers/cases/fixture-unowned-file.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D190'; Path = 'tools/tests/suites/build-consumers/cases/open-work.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D191'; Path = 'tools/tests/suites/build-consumers/cases/retired-consumer-back.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D192'; Path = 'tools/tests/suites/build-consumers/cases/retired-consumer-named.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D193'; Path = 'tools/tests/suites/build-consumers/cases/retired-language-target.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D194'; Path = 'tools/tests/suites/build-consumers/cases/retired-name.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D195'; Path = 'tools/tests/suites/build-consumers/cases/revision-setting-commented.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D196'; Path = 'tools/tests/suites/build-consumers/cases/scope-narrowed.ps1'; Disposition = 'keep'; Note = 'Exercises build-consumers fixture references.' }
        @{ Id = 'D197'; Path = 'tools/tests/suites/build-consumers/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-consumers.' }
        @{ Id = 'D198'; Path = 'tools/tests/suites/build-dotnet-pack/inventory.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-dotnet-pack.' }
        @{ Id = 'D199'; Path = 'tools/tests/suites/build-dotnet-pack/run.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-dotnet-pack.' }
        @{ Id = 'D200'; Path = 'tools/tests/suites/build-linux-cpu/cases/check-rust-worker.ps1'; Disposition = 'keep'; Note = 'Exercises build-linux-cpu fixture references.' }
        @{ Id = 'D201'; Path = 'tools/tests/suites/build-linux-cpu/cases/startup-blank.ps1'; Disposition = 'keep'; Note = 'Exercises build-linux-cpu fixture references.' }
        @{ Id = 'D202'; Path = 'tools/tests/suites/build-run-history/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses movement subjects in run history controls.' }
        @{ Id = 'D203'; Path = 'tools/tests/suites/build-target/cases/csharp-outside-files.ps1'; Disposition = 'keep'; Note = 'Exercises build-target fixture references.' }
        @{ Id = 'D204'; Path = 'tools/tests/suites/build-target/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-target.' }
        @{ Id = 'D205'; Path = 'tools/tests/suites/build-target/rust-starts.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in build-target.' }
        @{ Id = 'D206'; Path = 'tools/tests/suites/build-website/cases/rust-guide.ps1'; Disposition = 'keep'; Note = 'Exercises build-website fixture references.' }
        @{ Id = 'D207'; Path = 'tools/tests/suites/discovery/cases/abi-case-extra.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D208'; Path = 'tools/tests/suites/discovery/cases/abi-case-missing.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D209'; Path = 'tools/tests/suites/discovery/cases/abi-case-reordered.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D210'; Path = 'tools/tests/suites/discovery/cases/abi-case-repeated.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D211'; Path = 'tools/tests/suites/discovery/cases/abi-expected-run.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D212'; Path = 'tools/tests/suites/discovery/cases/abi-guest-failed.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D213'; Path = 'tools/tests/suites/discovery/cases/abi-guest-not-run.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D214'; Path = 'tools/tests/suites/discovery/cases/abi-list-missing.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D215'; Path = 'tools/tests/suites/discovery/cases/abi-totals-changed.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D216'; Path = 'tools/tests/suites/discovery/cases/catalog-nonzero-exit.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D217'; Path = 'tools/tests/suites/discovery/cases/changed-experience.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D218'; Path = 'tools/tests/suites/discovery/cases/changed-package-input.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D219'; Path = 'tools/tests/suites/discovery/cases/changed-shared-input.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D220'; Path = 'tools/tests/suites/discovery/cases/check-missing-target.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D221'; Path = 'tools/tests/suites/discovery/cases/duplicate-case.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D222'; Path = 'tools/tests/suites/discovery/cases/duplicate-package.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D223'; Path = 'tools/tests/suites/discovery/cases/duplicate-record.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D224'; Path = 'tools/tests/suites/discovery/cases/experience-both-suites.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D225'; Path = 'tools/tests/suites/discovery/cases/experience-no-suite.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D226'; Path = 'tools/tests/suites/discovery/cases/guest-timeout.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D227'; Path = 'tools/tests/suites/discovery/cases/nested-checkout.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D228'; Path = 'tools/tests/suites/discovery/cases/omitted-language.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D229'; Path = 'tools/tests/suites/discovery/cases/package-moved-declared.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D230'; Path = 'tools/tests/suites/discovery/cases/package-moved-undeclared.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D231'; Path = 'tools/tests/suites/discovery/cases/pending-member-early.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D232'; Path = 'tools/tests/suites/discovery/cases/receipt-refused-startup.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D233'; Path = 'tools/tests/suites/discovery/cases/removed-language.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D234'; Path = 'tools/tests/suites/discovery/cases/runtime-key-refresh.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D235'; Path = 'tools/tests/suites/discovery/cases/second-suite-declared.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D236'; Path = 'tools/tests/suites/discovery/cases/second-suite-undeclared.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D237'; Path = 'tools/tests/suites/discovery/cases/stage1-fixture-case-drift.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D238'; Path = 'tools/tests/suites/discovery/cases/stale-report.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D239'; Path = 'tools/tests/suites/discovery/cases/unknown-addon-cli.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D240'; Path = 'tools/tests/suites/discovery/cases/unknown-package-language.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D241'; Path = 'tools/tests/suites/discovery/cases/unknown-suite.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D242'; Path = 'tools/tests/suites/discovery/cases/unreadable-manifest.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D243'; Path = 'tools/tests/suites/discovery/cases/unrelated-change.ps1'; Disposition = 'keep'; Note = 'Exercises discovery fixture references.' }
        @{ Id = 'D244'; Path = 'tools/tests/suites/discovery/helpers.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in discovery.' }
        @{ Id = 'D245'; Path = 'tools/tests/suites/discovery/run.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in discovery.' }
        @{ Id = 'D246'; Path = 'tools/tests/suites/gameplay-common.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-common.ps1.' }
        @{ Id = 'D247'; Path = 'tools/tests/suites/gameplay-compare/cases/stale-movement-revision.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-compare fixture references.' }
        @{ Id = 'D248'; Path = 'tools/tests/suites/gameplay-compare/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-compare.' }
        @{ Id = 'D249'; Path = 'tools/tests/suites/gameplay-compare/suite.psd1'; Disposition = 'keep'; Note = 'Declares gameplay-compare cases.' }
        @{ Id = 'D250'; Path = 'tools/tests/suites/gameplay-contact-lifecycle/cases/scenario-original-a-before-passive-b.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-contact-lifecycle fixture references.' }
        @{ Id = 'D251'; Path = 'tools/tests/suites/gameplay-d29/cases/full-display-exact-projection.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-d29 fixture references.' }
        @{ Id = 'D252'; Path = 'tools/tests/suites/gameplay-d29/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-d29.' }
        @{ Id = 'D253'; Path = 'tools/tests/suites/gameplay-full-plan/cases/early-movement-refuses-full-review.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-full-plan fixture references.' }
        @{ Id = 'D254'; Path = 'tools/tests/suites/gameplay-full-plan/receipt.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-full-plan.' }
        @{ Id = 'D255'; Path = 'tools/tests/suites/gameplay-full-plan/suite.psd1'; Disposition = 'keep'; Note = 'Declares gameplay-full-plan cases.' }
        @{ Id = 'D256'; Path = 'tools/tests/suites/gameplay-movement/cases/early-dwell-disagreement.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D257'; Path = 'tools/tests/suites/gameplay-movement/cases/early-entry-disagreement.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D258'; Path = 'tools/tests/suites/gameplay-movement/cases/first-return-after-take.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D259'; Path = 'tools/tests/suites/gameplay-movement/cases/first-return-different-body.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D260'; Path = 'tools/tests/suites/gameplay-movement/cases/first-return-duplicate-motion.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D261'; Path = 'tools/tests/suites/gameplay-movement/cases/first-return-no-retirement.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D262'; Path = 'tools/tests/suites/gameplay-movement/cases/first-return-stale-owner.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D263'; Path = 'tools/tests/suites/gameplay-movement/cases/five-movement-checkpoints.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D264'; Path = 'tools/tests/suites/gameplay-movement/cases/lane-wrong-outward.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D265'; Path = 'tools/tests/suites/gameplay-movement/cases/lane-wrong-snapshot.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D266'; Path = 'tools/tests/suites/gameplay-movement/cases/protocol-movement-checkpoints.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-movement fixture references.' }
        @{ Id = 'D267'; Path = 'tools/tests/suites/gameplay-movement/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-movement.' }
        @{ Id = 'D268'; Path = 'tools/tests/suites/gameplay-movement/suite.psd1'; Disposition = 'keep'; Note = 'Declares gameplay-movement cases.' }
        @{ Id = 'D269'; Path = 'tools/tests/suites/gameplay-rejoin/cases/latest-confirmation-at-dispatch.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-rejoin fixture references.' }
        @{ Id = 'D270'; Path = 'tools/tests/suites/gameplay-rejoin/cases/stale-motion-generation.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-rejoin fixture references.' }
        @{ Id = 'D271'; Path = 'tools/tests/suites/gameplay-rejoin/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-rejoin.' }
        @{ Id = 'D272'; Path = 'tools/tests/suites/gameplay-replacement/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-replacement.' }
        @{ Id = 'D273'; Path = 'tools/tests/suites/gameplay-trace/cases/missing-view-observation.ps1'; Disposition = 'keep'; Note = 'Exercises gameplay-trace fixture references.' }
        @{ Id = 'D274'; Path = 'tools/tests/suites/gameplay-trace/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-trace.' }
        @{ Id = 'D275'; Path = 'tools/tests/suites/gameplay-trial-baselines/fixture.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in gameplay-trial-baselines.' }
        @{ Id = 'D276'; Path = 'tools/tests/suites/launch-fixtures/cases/observations-and-projection-rows.ps1'; Disposition = 'keep'; Note = 'Exercises launch-fixtures fixture references.' }
        @{ Id = 'D277'; Path = 'tools/tests/suites/launch-pins/cases/changed-module.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D278'; Path = 'tools/tests/suites/launch-pins/cases/changed-staged-byte.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D279'; Path = 'tools/tests/suites/launch-pins/cases/diagnostic-identity.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D280'; Path = 'tools/tests/suites/launch-pins/cases/diagnostic-requires-stage.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D281'; Path = 'tools/tests/suites/launch-pins/cases/raw-definition-bytes.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D282'; Path = 'tools/tests/suites/launch-pins/cases/stock-identity.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D283'; Path = 'tools/tests/suites/launch-pins/cases/unsupported-schema.ps1'; Disposition = 'keep'; Note = 'Exercises launch-pins fixture references.' }
        @{ Id = 'D284'; Path = 'tools/tests/suites/launch-pins/stage.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in launch-pins.' }
        @{ Id = 'D285'; Path = 'tools/tests/suites/launch-startup/cases/absent-addon.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D286'; Path = 'tools/tests/suites/launch-startup/cases/catalog-blank-elsewhere.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D287'; Path = 'tools/tests/suites/launch-startup/cases/catalog-changed.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D288'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-assemblyscript.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D289'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-c.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D290'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-c3.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D291'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-cpp.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D292'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-csharp.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D293'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-luau.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D294'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-odin.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D295'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-rust.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D296'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement-zig.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D297'; Path = 'tools/tests/suites/launch-startup/cases/catalog-movement.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D298'; Path = 'tools/tests/suites/launch-startup/cases/catalog-unknown.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D299'; Path = 'tools/tests/suites/launch-startup/cases/fallback-movement.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D300'; Path = 'tools/tests/suites/launch-startup/cases/guest-required.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D301'; Path = 'tools/tests/suites/launch-startup/cases/linked-package.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D302'; Path = 'tools/tests/suites/launch-startup/cases/manifest-at-limit.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D303'; Path = 'tools/tests/suites/launch-startup/cases/manifest-oversized.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D304'; Path = 'tools/tests/suites/launch-startup/cases/missing-mode.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D305'; Path = 'tools/tests/suites/launch-startup/cases/missing-profile.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D306'; Path = 'tools/tests/suites/launch-startup/cases/mode-mismatch.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D307'; Path = 'tools/tests/suites/launch-startup/cases/reserved-id.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D308'; Path = 'tools/tests/suites/launch-startup/cases/undeclared-addon.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D309'; Path = 'tools/tests/suites/launch-startup/cases/unused-addon.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D310'; Path = 'tools/tests/suites/launch-startup/cases/wrong-realm.ps1'; Disposition = 'keep'; Note = 'Exercises launch-startup fixture references.' }
        @{ Id = 'D311'; Path = 'tools/tests/suites/launch-startup/helpers.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in launch-startup.' }
        @{ Id = 'D312'; Path = 'tools/tests/suites/launch-startup/run.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in launch-startup.' }
        @{ Id = 'D313'; Path = 'tools/tests/suites/launch-startup/suite.psd1'; Disposition = 'keep'; Note = 'Declares launch-startup cases.' }
        @{ Id = 'D314'; Path = 'tools/tests/suites/launch-trial-closure/baselines.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in launch-trial-closure.' }
        @{ Id = 'D315'; Path = 'tools/tests/suites/layout/cases/addon-toolchain.ps1'; Disposition = 'keep'; Note = 'Exercises layout fixture references.' }
        @{ Id = 'D316'; Path = 'tools/tests/suites/layout/cases/fixture-sdk-links.ps1'; Disposition = 'keep'; Note = 'Exercises layout fixture references.' }
        @{ Id = 'D317'; Path = 'tools/tests/suites/layout/cases/language-catalog.ps1'; Disposition = 'keep'; Note = 'Exercises layout fixture references.' }
        @{ Id = 'D318'; Path = 'tools/tests/suites/layout/cases/platform-entry-points.ps1'; Disposition = 'keep'; Note = 'Exercises layout fixture references.' }
        @{ Id = 'D319'; Path = 'tools/tests/suites/native-abi/cases/guest-terminal.ps1'; Disposition = 'keep'; Note = 'Exercises native-abi fixture references.' }
        @{ Id = 'D320'; Path = 'tools/tests/suites/native-abi/evidence.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in native-abi.' }
        @{ Id = 'D321'; Path = 'tools/tests/suites/native-abi/replay.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in native-abi.' }
        @{ Id = 'D322'; Path = 'tools/tests/suites/rendering-frame-evidence/cases/request-before-extraction.ps1'; Disposition = 'keep'; Note = 'Exercises rendering-frame-evidence fixture references.' }
        @{ Id = 'D323'; Path = 'tools/tests/suites/rendering-frame-evidence/cases/wrong-request-kind.ps1'; Disposition = 'keep'; Note = 'Exercises rendering-frame-evidence fixture references.' }
        @{ Id = 'D324'; Path = 'tools/tests/suites/rendering-frame-evidence/fixtures.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frame-evidence.' }
        @{ Id = 'D325'; Path = 'tools/tests/suites/rendering-frames/cases/contact-after-movement.ps1'; Disposition = 'keep'; Note = 'Exercises rendering-frames fixture references.' }
        @{ Id = 'D326'; Path = 'tools/tests/suites/rendering-frames/cases/held-frame-pair.ps1'; Disposition = 'keep'; Note = 'Exercises rendering-frames fixture references.' }
        @{ Id = 'D327'; Path = 'tools/tests/suites/rendering-frames/cases/movement-window.ps1'; Disposition = 'keep'; Note = 'Exercises rendering-frames fixture references.' }
        @{ Id = 'D328'; Path = 'tools/tests/suites/rendering-frames/control.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frames.' }
        @{ Id = 'D329'; Path = 'tools/tests/suites/rendering-frames/readback.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frames.' }
        @{ Id = 'D330'; Path = 'tools/tests/suites/rendering-frames/README.md'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frames.' }
        @{ Id = 'D331'; Path = 'tools/tests/suites/rendering-frames/review.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frames.' }
        @{ Id = 'D332'; Path = 'tools/tests/suites/rendering-frames/run.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frames.' }
        @{ Id = 'D333'; Path = 'tools/tests/suites/rendering-frames/snapshot.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-frames.' }
        @{ Id = 'D334'; Path = 'tools/tests/suites/rendering-frames/suite.psd1'; Disposition = 'keep'; Note = 'Declares rendering-frames cases.' }
        @{ Id = 'D335'; Path = 'tools/tests/suites/rendering-physics/cases/hold-wrong-extraction-screen.ps1'; Disposition = 'keep'; Note = 'Exercises rendering-physics fixture references.' }
        @{ Id = 'D336'; Path = 'tools/tests/suites/rendering-physics/occurrence.ps1'; Disposition = 'keep'; Note = 'Uses fixture names in rendering-physics.' }
        @{ Id = 'D337'; Path = 'tools/tests/world.ps1'; Disposition = 'keep'; Note = 'Pins the addon catalog in world receipts.' }
    )

    # Matches the search but consumes nothing.
    Excluded = @(
        # Incidental three-letter matches in binary assets. Keep the search active for every other file.
        @{ Path = 'assets/materials/foundry-material-starters.blend'; Reason = 'Binary material source.' }
        @{ Path = 'assets/materials/foundry-material-swatches.glb'; Reason = 'Binary material previews.' }
        @{ Path = 'assets/props/utility-drum.blend'; Reason = 'Binary prop source.' }
        @{ Path = 'assets/props/utility-drum.glb'; Reason = 'Binary prop mesh.' }
        @{ Path = 'assets/characters/garage-mechanic/garage-mechanic.blend'; Reason = 'Binary character source.' }
        @{ Path = 'assets/packs/foundry_face_cc0.zip'; Reason = 'Compressed face asset pack.' }
        @{ Path = 'assets/prototypes/clothing/workwear-study.blend'; Reason = 'Binary clothing study.' }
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
        @{ Path = 'tools/addons/dotnet/pack.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; Replacement = 'tools/addons/dotnet/pack'; State = 'done'; Result = 'workspace/consumers-built' }
        @{ Path = 'tools/addons/dotnet/validate.mjs'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'validator-refuses'; Replacement = 'tools/addons/dotnet/pack'; State = 'done'; Result = 'workspace/consumers-built' }
        @{ Path = 'tools/addons/dotnet/build.ps1'; Part = 'Build-ManagedPayload'; Decision = 'rewrite'; Owner = 'Tooling & Builds'; ClosedBy = 'adapter-bytes'; Replacement = 'tools/addons/dotnet/pack'; State = 'done'; Result = 'workspace/consumers-built' }
        @{ Path = 'tools/addons/dotnet/bindings.ps1'; Decision = 'keep'; Reason = 'Filters the table from the MSBuild generator.' }
        @{ Path = 'tools/addons/dotnet/bindings.proj'; Decision = 'keep'; Reason = 'Drives the MSBuild generator.' }
    )


    # The link the impairment proxy makes. Testing & Validation runs the proxy with these.
    Network = @{
        Origin = 'Inherited EGP values, not WRECKSHOP measurements or limits.'
        Seed = 1729
        Average = @{ OneWayMs = 23; JitterMs = 4; LossPercent = 0.5 }
        Impaired = @{ OneWayMs = 95; JitterMs = 22; LossPercent = 4 }
        DeclaredBeforeRun = 'Networking declares the connection timeout, session capacity, input queue limit, reorder rate, dropped run length and run length in the run record before the run.'
    }

    # The old identity, impairment and rejoin scenarios as a case list, taken from coverage/fixtures.md,
    # acceptance.md R4 and runtime.md. None is implemented. Stage is the delivery stage that runs the
    # case and Owner the role that runs it. Testing & Validation supplies the proxy and observations.
    Scenarios = @(
        @{ Id = 'R4-IDENTITY-01'; Name = 'identity'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'
           Setup = 'A headless server and two clients, A and B, each with its own admitted credential.'
           Action = 'Both join. B then sends a game message that names the stable player ID of A.'
           Expect = 'The server trace and both rosters show two player IDs that differ, and a fresh connection ID for every attempt. The message from B changes nothing for A.'
           MustFail = 'A server that takes the player ID from a game message gives B the objects of A.' }
        @{ Id = 'R4-IDENTITY-02'; Name = 'identity'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'
           Setup = 'Client A is connected as player P and controls an object.'
           Action = 'A second live client presents the credential of P, then the first client sends more input.'
           Expect = 'The old generation is retired and its control, seat and leases released. P keeps its ID, gets the current baseline, and one generation controls P at any time.'
           MustFail = 'Input from the retired generation moves the object.' }
        @{ Id = 'R4-IDENTITY-03'; Name = 'identity'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'
           Setup = 'Player P is connected under a display name.'
           Action = 'A different player joins with the same requested name.'
           Expect = 'Both stay in the roster under their own player IDs. Neither loses control.'
           MustFail = 'Matching by name replaces P.' }
        @{ Id = 'R4-IDENTITY-04'; Name = 'identity'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'
           Setup = 'Two clients, where one replicated field has the audience of player A only.'
           Action = 'A changes the field while both clients are connected, and B then reconnects.'
           Expect = 'An observer that is not the sending code reads what B receives after decryption and the state of B, and never finds the value. A receives it. The audience is filtered before serialization.'
           MustFail = 'A server that sends every field to every client puts the value in a decoded message at B.' }
        @{ Id = 'R4-IDENTITY-05'; Name = 'identity'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/signal-recovery/swarm/SignalRecoverySwarm.csproj'
           Setup = 'A server whose declared session capacity is filled by admitted clients that are all moving.'
           Action = 'One more client with a valid credential joins.'
           Expect = 'It is refused with a reason and takes no seat or session state. Every admitted client keeps its control and sees every accepted input applied.'
           MustFail = 'A server that admits it lists one player more than the capacity, or one that makes room for it drops an admitted client.' }
        @{ Id = 'R4-IMPAIRMENT-01'; Name = 'impairment'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'
           Setup = 'A real link through the seeded UDP impairment proxy with declared delay, jitter and loss. The proxy keeps its trace and seed.'
           Action = 'A moves an object through the sensor while B watches.'
           Expect = 'At each matching confirmed tick the authority and both clients agree on position in millimetres, ownership, revision and contact count. The proxy trace shows packets delayed and dropped.'
           MustFail = 'A run whose trace shows no dropped or delayed packet fails, as does a client that keeps a predicted position past its correction.' }
        @{ Id = 'R4-IMPAIRMENT-02'; Name = 'impairment'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'
           Setup = 'The same link, with the proxy dropping acknowledgments to A and reordering packets. A datagram repeated by the proxy proves nothing, because the transport refuses it before decryption.'
           Action = 'A sends a counted sequence of inputs, so it resends unacknowledged entries in new packets.'
           Expect = 'The server trace shows one entry received in more than one packet. Each accepted input is applied once, in sequence order. The movement count equals the accepted input count, and no cue repeats.'
           MustFail = 'A server without duplicate rejection at input admission applies more movements than inputs accepted.' }
        @{ Id = 'R4-IMPAIRMENT-03'; Name = 'impairment'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'
           Setup = 'Two connected clients, then loss on one link long enough to pass the acknowledged baseline.'
           Action = 'The other client keeps moving the object, then the loss ends.'
           Expect = 'The affected client is corrected or resynchronized to the current authoritative state, the resync is recorded and no earlier cue plays.'
           MustFail = 'A client left on a stale state, or one that replays the missed contacts, differs from the trace.' }
        @{ Id = 'R4-IMPAIRMENT-04'; Name = 'impairment'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'
           Setup = 'Input queues at their declared limit.'
           Action = 'One client sends input faster than the server admits it while another plays normally.'
           Expect = 'Excess input is refused with a reason and counted. The tick rate holds and the other player sees every accepted input applied.'
           MustFail = 'An unbounded queue reports no refusal.' }
        @{ Id = 'R4-IMPAIRMENT-05'; Name = 'impairment'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'
           Setup = 'The proxy drops chosen packets from A on demand and records each drop.'
           Action = 'Drop the packet that carries a one-shot control request, then drop a run of held input longer than one packet repeats.'
           Expect = 'The one-shot request takes effect once, in order, and is acknowledged. Each tick of the lost run uses neutral intent and the gap is reported.'
           MustFail = 'A request sent unreliably never takes effect, or a server that repeats the last direction moves the object during the gap.' }
        @{ Id = 'R4-IMPAIRMENT-06'; Name = 'impairment'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/network-impairment/network_impairment.tscn'
           Setup = 'The impaired profile with its jitter and no loss.'
           Action = 'A sends held movement while B watches.'
           Expect = 'The proxy trace shows delays that differ from packet to packet. Each input is applied once at its target tick or reported late, late held movement is discarded, and B matches the authority at confirmed ticks.'
           MustFail = 'A run whose trace shows one constant delay fails, as does a server that applies a late held input or two held inputs in one tick.' }
        @{ Id = 'R4-REJOIN-01'; Name = 'rejoin'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'A and B are connected. B controls an object.'
           Action = 'Kill the client of B and start it again inside the connection timeout.'
           Expect = 'The player ID is the same and the connection ID new. The server releases the old generation, sends the current baseline and replays no contact cue. B can take control again.'
           MustFail = 'Reusing the connection ID leaves the returning player blocked until the timeout.' }
        @{ Id = 'R4-REJOIN-02'; Name = 'rejoin'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'A and B are connected. B controls an object.'
           Action = 'B leaves cleanly, A moves the object, then B joins again.'
           Expect = 'Control is released on leave. B receives the position A left, under the same player ID, with no earlier cue.'
           MustFail = 'A baseline from before the leave shows the old position.' }
        @{ Id = 'R4-REJOIN-03'; Name = 'rejoin'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'A and B are connected.'
           Action = 'Kill the client of B and start it again only after the connection timeout.'
           Expect = 'The server has removed the old connection once. B joins under the same player ID with one roster entry and the current baseline.'
           MustFail = 'Two roster entries, or control still held by the dead connection.' }
        @{ Id = 'R4-REJOIN-04'; Name = 'rejoin'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'A and B are connected, with one object created and then deleted, and its entity slot reused.'
           Action = 'A third client C joins late.'
           Expect = 'C receives only the current objects. The deleted one is absent and a handle to it is refused as stale.'
           MustFail = 'A baseline that holds the deleted object, or a stale handle that reaches the reused slot.' }
        @{ Id = 'R4-REJOIN-05'; Name = 'rejoin'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'A is connected, controls an object and has moved it from its start position. B has never joined.'
           Action = 'B joins for the first time.'
           Expect = 'B receives the position, owner, revision and contact count that the authority trace holds, and plays no earlier cue.'
           MustFail = 'A baseline built from the spawn state shows the start position, or B plays the contacts made before it joined.' }
        @{ Id = 'R4-REJOIN-06'; Name = 'rejoin'; Check = 'R4'; Stage = 1; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'B is connected and controls an object.'
           Action = 'B rejoins while its old connection is still open, takes control, and the disconnect notice of the old connection is handled afterwards.'
           Expect = 'The notice affects only the retired generation. The new one keeps its roster entry and control.'
           MustFail = 'A server that handles the notice by player ID removes the returned player or releases its new control.' }
        @{ Id = 'R4-REJOIN-07'; Name = 'rejoin'; Check = 'R4'; Stage = 3; Owner = 'Networking'
           Source = 'egp-validation/project-overlay/tests/networking/network_scenarios.tscn'
           Setup = 'A and B are connected and B may receive directed messages.'
           Action = 'Queue one message for B and reconnect B before delivery. Queue another and let its expiry tick pass before delivery.'
           Expect = 'Neither message arrives, observed in what B receives after decryption.'
           MustFail = 'A queue keyed by player ID delivers the first to the new connection, and one without expiry delivers the second.' }
    )

    # The consumers-built command needs matching artifacts. State is 'not run'
    # or 'passed', and 'passed' needs Result, a current passing receipt.
    Heavy = @(
        @{ Id = 'artifacts-current'; State = 'passed'; Result = 'workspace/consumers-built' }
        @{ Id = 'exports-built'; State = 'passed'; Result = 'workspace/consumers-built' }
        @{ Id = 'no-build-paths'; State = 'passed'; Result = 'workspace/consumers-built' }
        @{ Id = 'startup-catalog'; State = 'passed'; Result = 'workspace/consumers-built' }
        @{ Id = 'startup-worker'; State = 'passed'; Result = 'workspace/consumers-built' }
        @{ Id = 'adapter-bytes'; State = 'passed'; Result = 'workspace/consumers-built' }
        @{ Id = 'validator-refuses'; State = 'passed'; Result = 'workspace/consumers-built' }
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
    Reference = @{ 'dotnet.wasm' = 'D929946D5F81F1E2D7513508F98F95A2C8927E1AE8CAD16DF452B4D96252A518'; 'addon.wrkd' = 'E1C52BDA89A5EBA4AB6B82673E6AB0E5DCF4D101251FCBC3F28349FAC6BAD5AF' }
}
