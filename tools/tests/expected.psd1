# Expected inventory for N0-REG. Written by hand from the plan, never from discovery.
# A 'current' entry must be found exactly once. A 'pending' entry must be absent: flip
# its State in the change that adds it. Testing & Validation writes, Tooling & Builds reviews.
@{
    Version = 1

    Members = @(
        @{ Path = 'game';                      Name = 'wreckshop';        State = 'current' }
        @{ Path = 'game/runtime/addon-worker'; Name = 'wreckshop-worker'; State = 'current' }
        @{ Path = 'game/shared/world';         Name = 'wreckshop-world';  State = 'pending'; Check = '0A' }
        @{ Path = 'tools/abi';                 Name = '';                 State = 'pending'; Check = '0B-REF' }
    )
    Excluded = 'engine/bevy', 'engine/bevy_replicon', 'engine/bevy_steamworks', 'engine/lightyear',
        'engine/rapier', 'engine/rapier/bindings/bevy_rapier', 'engine/wasmtime'

    # Reference only until the Engine manifest split; no script reads Roles.
    Roles = @(
        @{ Id = 'client'; State = 'pending'; Subject = 'game/platform/client' }
        @{ Id = 'server'; State = 'pending'; Subject = 'game/platform/server' }
    )

    Languages = 'rust', 'c', 'cpp', 'zig', 'odin', 'c3', 'assemblyscript', 'csharp', 'luau'

    # Every pinned download by name, written by hand. A pin added, removed or renamed changes this list.
    Pins = @{
        'tools/windows/packages.psd1' = 'xmake', 'zig', 'odin', 'wasi', 'c3', 'node', 'asc', 'binaryen', 'long',
            'dotnet', 'monowasi', 'monosdk', 'monotargets', 'luau', 'luauc'
        'tools/windows/rust.psd1' = 'cargo', 'rustc', 'rustfmt', 'rust-std', 'rust-mingw', 'wasm-std',
            'wasm32-wasip1', 'wasm32-wasip2', 'wasm32-wasip3'
    }

    Packages = @(
        @{ Id = 'movement-rust'; Language = 'rust'; Path = 'addons/rust/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.rs', 'bridge.rs') }
        @{ Id = 'movement-c'; Language = 'c'; Path = 'addons/c/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.c', 'bridge.c') }
        @{ Id = 'movement-cpp'; Language = 'cpp'; Path = 'addons/cpp/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.cpp', 'bridge.cpp') }
        @{ Id = 'movement-zig'; Language = 'zig'; Path = 'addons/zig/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.zig', 'bridge.zig') }
        @{ Id = 'movement-odin'; Language = 'odin'; Path = 'addons/odin/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.odin') }
        @{ Id = 'movement-c3'; Language = 'c3'; Path = 'addons/c3/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.c3') }
        @{ Id = 'movement-assemblyscript'; Language = 'assemblyscript'; Path = 'addons/assemblyscript/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.ts') }
        @{ Id = 'movement-csharp'; Language = 'csharp'; Path = 'addons/csharp/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('Egp.Addon.csproj', 'addon.cs', 'FeatureChecks.cs', 'Gameplay/Egp.Gameplay.csproj', 'Gameplay/MovementRule.cs')
           Assemblies = 'Egp.Addon.dll', 'Egp.Gameplay.dll', 'Egp.Managed.Sdk.dll' }
        @{ Id = 'movement-luau'; Language = 'luau'; Path = 'addons/luau/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.luau') }
    )

    Experiences = @(
        @{ Id = 'movement'; Path = 'experiences/movement'; Version = '0.1.0'; GameMode = 'movement'; State = 'current'
           Addons = @('movement-rust'); Client = @('movement-rust'); Server = @('movement-rust') }
        @{ Id = 'blank'; Path = 'experiences/blank'; Version = '0.1.0'; GameMode = 'none'; State = 'pending'; Check = 'CORE-00'
           Suite = 'startup'; Addons = @(); Client = @(); Server = @() }
    )

    # --catalog stays these 10 lines. 'blank' is loaded from its folder, never listed here.
    Catalog = 'movement', 'movement-assemblyscript', 'movement-c', 'movement-c3', 'movement-cpp', 'movement-csharp', 'movement-luau', 'movement-odin', 'movement-rust', 'movement-zig'

    Suites = @(
        # One case per package: the shared worker fixture. Client and server execution is later.
        @{ Id = 'movement-abi-v2'; State = 'current'; Runner = 'worker'; Abi = 2; Cases = @('shared-worker-fixture') }
        # Negative controls run by 'layout' (tools/tests/discovery.ps1).
        @{ Id = 'discovery'; State = 'current'; Runner = 'script'; Cases = @('positive-control', 'extra-member-undeclared', 'extra-member-declared', 'missing-member', 'package-moved-declared', 'package-moved-undeclared', 'second-suite-declared', 'second-suite-undeclared', 'unknown-suite', 'missing-suite', 'missing-source', 'omitted-language', 'duplicate-package', 'duplicate-case', 'unreadable-manifest', 'changed-experience', 'pending-member-early', 'pin-unknown', 'pin-renamed', 'line-endings-fixed', 'large-disk-use', 'failed-receipt-exit-code', 'nested-checkout', 'unknown-addon-cli', 'removed-language', 'member-single-quoted', 'member-path-dependency', 'member-renamed', 'empty-source', 'validation-extra-key', 'extra-source', 'extra-tests-file', 'duplicate-record', 'commands-drift', 'checks-drift', 'test-expected-run', 'test-listed-should-panic', 'test-ignored-extra', 'test-should-panic-extra', 'test-doc-extra', 'test-shared-name', 'test-total-mismatch', 'catalog-arguments', 'catalog-step-failure', 'receipt-missing-tool', 'receipt-refused-toolchain', 'check-missing-target', 'stale-report', 'diff-unicode-name', 'diff-git-failure', 'result-duplicate', 'result-missing', 'result-unexpected', 'result-none', 'changed-package-input', 'changed-shared-input', 'unrelated-change', 'runtime-key-refresh', 'unknown-package-language', 'layout-inputs-stale', 'stale-failed-receipt', 'catalog-nonzero-exit') }
        # S0-4, tools/tests/target.ps1. The first suite needs no toolchain, the second a finished build.
        @{ Id = 'target-source'; State = 'current'; Runner = 'script'; Cases = @('source-names', 'result-names-gnu', 'result-code-names-gnu', 'plan-names-gnu', 'gnu-linker-table', 'linker-arguments', 'linker-no-stack', 'linker-other-stack', 'linker-reads-environment', 'linker-flags-commented', 'gnu-pin', 'gnu-variable', 'unused-exception', 'leftover-install', 'gnu-graph', 'record-intact', 'record-other-pins', 'record-missing-folder', 'record-changed-byte', 'record-deleted-file', 'record-extra-script', 'record-extra-metadata', 'record-hidden-file', 'record-link', 'install-replaces-unrecorded', 'install-keeps-old-on-failure', 'engine-suite-commands', 'engine-suite-settings', 'engine-suite-unknown', 'engine-suite-typed-config',
                'engine-table-entry', 'engine-patch-rows', 'engine-graph-registry-crate', 'engine-suite-run',
                'engine-names-compared', 'engine-program-size', 'engine-names-tracked', 'engine-suite-time-limit', 'engine-graph-threads', 'engine-locks-tracked', 'engine-lock-restored', 'engine-lock-records', 'engine-suite-wasi',
                'setup-engine-tests', 'setup-engine-tests-refused', 'inherited-settings', 'cargo-config-worktree', 'cargo-config-edited', 'cargo-config-uncommitted', 'cargo-config-above', 'cargo-config-home', 'cargo-config-own', 'cargo-config-clone', 'cargo-config-stops-cargo', 'notices-starts-cargo-guarded', 'cargo-config-argument', 'cargo-rest-of-line', 'planted-git', 'planted-git-by-name', 'git-in-shared-folder', 'git-missing', 'engine-names-no-commit', 'compile-recorded', 'compile-unrecorded', 'compile-other-pins', 'compile-changed-compiler', 'compile-linked-toolchain', 'compile-changed-wrapper', 'compile-guest-unrecorded', 'compile-changed-linker', 'compile-linked-linker', 'module-replaced', 'archive-outside-settings', 'csharp-outside-files', 'program-intact', 'program-no-high-entropy', 'program-no-randomization', 'program-no-execute-lost', 'program-other-stack', 'program-gnu-runtime', 'program-stale-gnu-build', 'program-own-library', 'program-missing-steam', 'program-libraries-beside', 'program-unknown-library', 'program-windows-name-beside', 'program-unusable-library', 'program-imports-outside-file', 'program-microsoft-runtime') }
        @{ Id = 'target-installed'; State = 'current'; Runner = 'script'; Cases = @('installed-files', 'installed-names', 'compiler-host', 'graph', 'graph-steam', 'program-host', 'program-worker') }
        # CORE-00: 14 pass, 18 refused, 3 controls. S0-8 and S0-7-protections.
        @{ Id = 'startup'; State = 'pending'; Check = 'CORE-00'; Runner = 'startup'
           Pass = @('blank', 'catalog-list', 'catalog-movement', 'catalog-movement-rust', 'catalog-movement-c', 'catalog-movement-cpp', 'catalog-movement-zig', 'catalog-movement-odin', 'catalog-movement-c3', 'catalog-movement-assemblyscript', 'catalog-movement-csharp', 'catalog-movement-luau', 'catalog-elsewhere', 'manifest-at-limit')
           Refused = @('unknown-experience', 'unknown-mode', 'empty-mode', 'missing-mode', 'mode-mismatch', 'absent-addon', 'undeclared-addon', 'unused-addon', 'wrong-realm', 'missing-profile', 'reserved-id', 'duplicate-id', 'guest-required', 'missing-argument', 'unknown-argument', 'catalog-unknown', 'manifest-oversized', 'linked-package')
           Control = @('fallback-movement', 'leftover-process', 'catalog-changed') }
        # 0A: 17 rule cases, 6 outside checks, 5 controls (S0-6).
        @{ Id = 'world'; State = 'pending'; Check = '0A'; Runner = 'world'; Cases = @('0A-W01', '0A-W02', '0A-W03', '0A-W04', '0A-W05', '0A-W06', '0A-W07', '0A-W08', '0A-W09', '0A-W10', '0A-W11', '0A-W12', '0A-W13', '0A-W14', '0A-W15', '0A-W16', '0A-W17', '0A-P1', '0A-P2', '0A-P3', '0A-P4', '0A-G1', '0A-M1', '0A-N1', '0A-N2', '0A-N3', '0A-N4', '0A-N5') }
        # 0B-REF Rust subset: wire cases V, R, N (S0-7) and protection cases A to E (Daybreak).
        @{ Id = 'worker-abi'; State = 'pending'; Check = '0B-REF'; Runner = 'worker'; Cases = @('V1', 'V2', 'V3', 'V4', 'V5', 'V6', 'V7', 'V8', 'V9', 'V10', 'V11', 'V12', 'V13', 'V14', 'V15', 'V16', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'R8', 'R9', 'R10', 'R11', 'R12', 'R13', 'R14', 'R15', 'R16', 'R17', 'R18', 'R19', 'R20', 'R21', 'R22', 'R23', 'R24', 'R25', 'R26', 'R27', 'R28', 'R29', 'R30', 'R31', 'R32', 'R33', 'R34', 'R35', 'N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'N9', 'A1', 'A2', 'A3', 'B1', 'B2', 'B3', 'B4', 'B5', 'B6', 'C1', 'C2', 'C3', 'C4', 'C5', 'C6', 'D1', 'D2', 'D3', 'D4', 'D5', 'D6', 'D7', 'E1', 'E2', 'E3', 'E4') }
    )

    # Reference only; the worker fixture is what checks exports. S0-3 changes these, Sources and Assemblies in its own change.
    Exports = @{
        direct = 'egp_buffer', 'egp_exchange'
        script = 'egp_buffer', 'egp_load', 'egp_exchange'
        dotnet = 'egp_managed_alloc', 'egp_managed_load', 'egp_managed_proof', 'egp_managed_features', 'egp_managed_ticks'
    }
    # Reference only, empty: the plan assigns no stable operation ID to the movement exchange yet.
    Operations = @()

    # xmake's command list and the launcher's ValidateSet, compared by 'layout'.
    Commands = @{
        Xmake = 'setup', 'doctor', 'list', 'build', 'test', 'run', 'catalog', 'addons', 'check', 'check-addon',
            'website', 'layout', 'target', 'engine-suite', 'run-history', 'upstream', 'stale'
        Launcher = 'setup', 'doctor', 'list', 'build', 'test', 'addons', 'check', 'check-addon', 'website',
            'layout', 'target', 'engine-suite', 'stale'
    }

    # Keyed by the test binary Cargo names; a repeated name must run that many times.
    # Names come from source, not from the plan. Compare them with the N0 report.
    UnitTests = @{
        wreckshop = @(
            'tests::physics_and_network_plugins_update_without_a_window_or_connection'
            'runtime::addon_host::tests::distinct_realms_cover_only_declared_and_available_addons'
            'runtime::addon_host::tests::movement_resolves_both_realms_and_all_language_variants'
            'runtime::addon_host::tests::catalog_lists_the_ten_frozen_lines'
            'runtime::addon_host::tests::folder_and_embedded_movement_definitions_agree'
            'runtime::addon_host::tests::blank_selects_no_mode_and_no_addons'
            'runtime::addon_host::tests::blank_is_described_from_its_folder_and_never_replaced'
            'runtime::addon_host::tests::empty_and_unknown_modes_never_become_none'
            'runtime::addon_host::tests::addon_lists_must_match_in_every_realm'
            'runtime::addon_host::tests::inconsistent_packages_are_refused_by_name'
            'runtime::addon_host::tests::definition_files_stop_at_the_size_limit'
            'runtime::addon_host::tests::links_below_the_package_root_are_refused'
            'runtime::addon_host::tests::definition_reads_stop_one_byte_past_the_limit'
            'runtime::addon_host::tests::ids_and_values_cannot_forge_output_lines'
            'runtime::addon_host::tests::opened_catalog_answers_blank_from_itself'
            'runtime::addon_host::tests::unreadable_entries_are_refused_by_name'
        )
        wreckshop_worker = @(
            'tests::accepts_an_empty_wasm_module'
            'tests::rejects_invalid_or_oversized_input'
            'check::tests::direct_guests_cannot_import_host_functions'
            'check::tests::runtime_imports_are_limited_to_the_selected_profile'
            'check::tests::rejects_excess_memory_and_incomplete_exchange_buffers'
            'check::tests::separate_stores_do_not_share_memory_or_fuel'
        )
    }
    # "binary: name" of each test allowed to be ignored. None today.
    IgnoredTests = @()

    # Every current package also has the subject equal to its Path.
    Subjects = @(
        @{ Id = 'workspace/build';                 State = 'current' }
        @{ Id = 'workspace/test';                  State = 'current' }
        @{ Id = 'workspace/addons';                State = 'current' }
        @{ Id = 'game/runtime/addon-worker/build'; State = 'current' }
        @{ Id = 'website/build';                   State = 'current' }
        @{ Id = 'workspace/discovery';             State = 'current'; Check = 'N0-REG' }
        @{ Id = 'workspace/target';                State = 'current' }
        @{ Id = 'engine/bevy/patched';             State = 'current' }
        @{ Id = 'engine/bevy/render';              State = 'current' }
        @{ Id = 'engine/rapier/3d';                State = 'current' }
        @{ Id = 'engine/rapier/2d';                State = 'current' }
        @{ Id = 'engine/bevy_replicon/core';       State = 'current' }
        @{ Id = 'engine/lightyear/patched';        State = 'current' }
        @{ Id = 'engine/lightyear/tests';          State = 'current' }
        @{ Id = 'engine/wasmtime/library';         State = 'current' }
        @{ Id = 'engine/wasmtime/runtime';         State = 'current' }
        @{ Id = 'engine/wasmtime/no-trap-handlers'; State = 'current' }
        @{ Id = 'workspace/baseline';              State = 'pending'; Check = 'N0' }
        @{ Id = 'workspace/consumers';             State = 'pending'; Check = 'R0' }
        @{ Id = 'game/platform/world';             State = 'pending'; Check = '0A' }
        @{ Id = 'experiences/blank/startup';       State = 'pending'; Check = 'CORE-00' }
        @{ Id = 'game/runtime/addon-worker/abi';   State = 'pending'; Check = '0B-REF' }
        @{ Id = 'game/platform/client';            State = 'pending' }
        @{ Id = 'game/platform/server';            State = 'pending' }
        @{ Id = 'engine/bevy/core';                State = 'pending' }
    )

    # Required files that must exist and hold content.
    Files = @(
        'xmake.lua', 'tools/xmake.ps1', 'tools/website/build.ps1',
        'editor/README.md', 'markdowns/plan/README.md', 'markdowns/team.md',
        'documents/index.md', 'documents/guides/check-an-addon.md',
        'website/astro.config.mjs', 'website/src/content.config.ts', 'website/package-lock.json',
        'game/main.rs', 'game/client/mod.rs', 'game/shared/mod.rs', 'game/server/mod.rs',
        'game/runtime/mod.rs', 'game/runtime/addon-host/mod.rs', 'game/runtime/bindings/mod.rs',
        'game/runtime/addon-worker/src/main.rs', 'game/runtime/addon-worker/src/check.rs',
        'sdk/abi/abi.h', 'sdk/languages/csharp/Bridge.cs', 'sdk/languages/csharp/Tick.cs',
        'sdk/languages/csharp/Egp.Managed.Sdk.csproj', 'sdk/runtimes/dotnet/reactor.c',
        'sdk/runtimes/luau/adapter.cpp',
        'tools/workspace.ps1', 'tools/cargo.ps1', 'tools/wreckshop.ps1',
        'tools/discovery.ps1', 'tools/runs.ps1', 'tools/retention.ps1', 'tools/tests/discovery.ps1',
        'tools/tests/target.ps1', 'tools/windows/target.ps1', 'tools/windows/toolchain.ps1',
        'tools/engine/suites.ps1', 'tools/engine/suites.psd1',
        'tools/engine/locks/bevy/Cargo.lock', 'tools/engine/locks/bevy_replicon/Cargo.lock', 'tools/engine/locks/lightyear/Cargo.lock',
        'tools/engine/locks/rapier/bindings/bevy_rapier/Cargo.lock', 'tools/engine/locks/wasmtime/Cargo.lock',
        'tools/engine/names/bevy.tsv', 'tools/engine/names/lightyear.tsv', 'tools/engine/names/lightyear-tests.tsv', 'tools/engine/names/rapier2d.tsv',
        'tools/engine/names/rapier3d.tsv', 'tools/engine/names/replicon.tsv', 'tools/engine/names/wasmtime.tsv', 'tools/engine/names/wasmtime-all.tsv',
        'tools/engine/names/wasmtime-no-traps.tsv'
    )

    # Compared with delivery.md "Qualification order". All open: listing a check claims no result.
    Checks = @(
        @{ Id = 'N0'; Lead = 'Tooling & Builds'; Stage = 0 }
        @{ Id = 'N0-REG'; Lead = 'Testing & Validation'; Stage = 0 }
        @{ Id = 'R0'; Lead = 'Testing & Validation'; Stage = 0 }
        @{ Id = '0A'; Lead = 'Engine'; Stage = 0 }
        @{ Id = 'CORE-00'; Lead = 'Addons & Experiences'; Stage = 0 }
        @{ Id = 'LIVE-01'; Lead = 'Networking'; Stage = 1 }
        @{ Id = 'EDIT-01'; Lead = 'Rendering & UI'; Stage = 2 }
        @{ Id = 'S0'; Lead = 'Rendering & UI'; Stage = 2 }
        @{ Id = 'N1'; Lead = 'Tooling & Builds'; Stage = 3 }
        @{ Id = '0B-REF'; Lead = 'Shared'; Stage = 3 }
        @{ Id = 'N2'; Lead = 'Shared'; Stage = 3 }
        @{ Id = '0B-LAB'; Lead = 'Testing & Validation'; Stage = 3 }
        @{ Id = '0B-CS'; Lead = 'Shared'; Stage = 3 }
        @{ Id = 'R1'; Lead = 'Engine'; Stage = 3 }
        @{ Id = 'R2'; Lead = 'Engine'; Stage = 3 }
        @{ Id = 'ISO-01'; Lead = 'Engine'; Stage = 3 }
        @{ Id = 'R3'; Lead = 'Rendering & UI'; Stage = 3 }
        @{ Id = 'R4'; Lead = 'Networking'; Stage = 3 }
        @{ Id = 'PROFILE-01'; Lead = 'Addons & Experiences'; Stage = 3 }
        @{ Id = 'STORE-01'; Lead = 'Server'; Stage = 3 }
        @{ Id = 'PLAY-01'; Lead = 'Addons & Experiences'; Stage = 3 }
        @{ Id = 'PLAY-02'; Lead = 'Addons & Experiences'; Stage = 3 }
        @{ Id = 'PLAY-03'; Lead = 'Addons & Experiences'; Stage = 3 }
        @{ Id = 'CORE-01'; Lead = 'Addons & Experiences'; Stage = 4 }
        @{ Id = 'PROFILE-02'; Lead = 'Addons & Experiences'; Stage = 3 }
        @{ Id = 'S1'; Lead = 'Rendering & UI'; Stage = 3 }
        @{ Id = 'N3'; Lead = 'Testing & Validation'; Stage = 4 }
        @{ Id = 'S2'; Lead = 'Rendering & UI'; Stage = 4 }
        @{ Id = 'S3'; Lead = 'Rendering & UI'; Stage = 4 }
        @{ Id = 'S4'; Lead = 'Rendering & UI'; Stage = 4 }
        @{ Id = 'STORE-02'; Lead = 'Server'; Stage = 4 }
        @{ Id = 'OPS-01'; Lead = 'Client'; Stage = 4 }
        @{ Id = 'OPS-02'; Lead = 'Networking'; Stage = 4 }
        @{ Id = 'STORE-03'; Lead = 'Server'; Stage = 4 }
        @{ Id = 'PROFILE-03'; Lead = 'Addons & Experiences'; Stage = 4 }
        @{ Id = 'OPS-03'; Lead = 'Addons & Experiences'; Stage = 4 }
        @{ Id = 'COMPAT-01'; Lead = 'Shared'; Stage = 4 }
        @{ Id = 'PLAY-04'; Lead = 'Addons & Experiences'; Stage = 4 }
        @{ Id = 'PLAY-05'; Lead = 'Networking'; Stage = 4 }
        @{ Id = 'TOOL-01'; Lead = 'Tooling & Builds'; Stage = 5 }
        @{ Id = 'TOOL-02'; Lead = 'Rendering & UI'; Stage = 5 }
        @{ Id = 'TOOL-03'; Lead = 'Tooling & Builds'; Stage = 5 }
        @{ Id = 'CREATOR-01'; Lead = 'Shared'; Stage = 5 }
        @{ Id = 'CREATOR-02'; Lead = 'Testing & Validation'; Stage = 5 }
        @{ Id = 'UI-01'; Lead = 'Client'; Stage = 5 }
        @{ Id = 'R5'; Lead = 'Tooling & Builds'; Stage = 5 }
        @{ Id = 'N4'; Lead = 'Tooling & Builds'; Stage = 5 }
        @{ Id = 'N5'; Lead = 'Engine'; Stage = 5 }
        @{ Id = 'R6'; Lead = 'Testing & Validation'; Stage = 5 }
        @{ Id = 'S5'; Lead = 'Rendering & UI'; Stage = 5 }
        @{ Id = 'S6'; Lead = 'Rendering & UI'; Stage = 5 }
        @{ Id = 'PLAY-06'; Lead = 'Addons & Experiences'; Stage = 5 }
        @{ Id = 'SPEECH-01'; Lead = 'Client'; Stage = 5 }
        @{ Id = 'FAIR-01'; Lead = 'Server'; Stage = 5 }
        @{ Id = 'PERF-01'; Lead = 'Server'; Stage = 5 }
        @{ Id = 'PERF-02'; Lead = 'Server'; Stage = 5 }
        @{ Id = 'PERF-03'; Lead = 'Client'; Stage = 5 }
        @{ Id = 'PERF-04'; Lead = 'Client'; Stage = 5 }
        @{ Id = 'PERF-05'; Lead = 'Testing & Validation'; Stage = 5 }
        @{ Id = 'REL-01'; Lead = 'Tooling & Builds'; Stage = 5 }
        @{ Id = 'REL-02'; Lead = 'Tooling & Builds'; Stage = 5 }
        @{ Id = 'LAUNCH-01'; Lead = 'MAIN'; Stage = 5 }
        @{ Id = 'V1-01'; Lead = 'MAIN'; Stage = 6 }
    )
}
