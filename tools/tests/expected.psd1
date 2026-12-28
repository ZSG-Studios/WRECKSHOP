# Expected inventory for N0-REG and the Stage 1 prerequisites. Written by hand from the plan, never from discovery.
# A 'current' entry must be found exactly once. A 'pending' entry must be absent: flip
# its State in the change that adds it. Testing & Validation writes, Tooling & Builds reviews.
@{
    Version = 1

    Members = @(
        @{ Path = 'game';                      Name = 'wreckshop';        State = 'current' }
        @{ Path = 'game/runtime/addon-worker'; Name = 'wreckshop-worker'; State = 'current' }
        @{ Path = 'tools/addons/dotnet/pack'; Name = 'wreckshop-dotnet-pack'; State = 'current' }
        @{ Path = 'game/shared/world';         Name = 'wreckshop-world';  State = 'current'; Check = '0A' }
        @{ Path = 'tools/abi';                 Name = '';                 State = 'pending'; Check = '0B-REF' }
    )
    Excluded = 'engine/bevy', 'engine/bevy_replicon', 'engine/bevy_steamworks', 'engine/lightyear',
        'engine/rapier', 'engine/rapier/bindings/bevy_rapier', 'engine/wasmtime'

    # Declared build roles. Live behavior and artifact evidence are tracked separately.
    Roles = @(
        @{ Id = 'client'; State = 'current'; Subject = 'game/platform/client' }
        @{ Id = 'server'; State = 'current'; Subject = 'game/platform/server' }
    )

    Languages = 'rust', 'c', 'cpp', 'zig', 'odin', 'c3', 'assemblyscript', 'csharp', 'luau'

    # Every pinned download by name, written by hand. A pin added, removed or renamed changes this list.
    Pins = @{
        'tools/windows/packages.psd1' = 'xmake', 'zig', 'odin', 'wasi', 'c3', 'node', 'asc', 'binaryen', 'long',
            'dotnet', 'monowasi', 'monosdk', 'monotargets', 'luau', 'luauc'
        'tools/windows/rust.psd1' = 'cargo', 'rustc', 'rustfmt', 'rust-std', 'rust-mingw', 'wasm-std'
    }

    Packages = @(
        @{ Id = 'movement-rust'; Language = 'rust'; Path = 'addons/rust/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'; ServerRequests = @('movement','read_x','contact')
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
           Sources = @('Wreck.Addon.csproj', 'addon.cs', 'FeatureChecks.cs', 'Gameplay/Wreck.Gameplay.csproj', 'Gameplay/MovementRule.cs')
           Assemblies = 'Wreck.Addon.dll', 'Wreck.Gameplay.dll', 'Wreck.Managed.Sdk.dll' }
        @{ Id = 'movement-luau'; Language = 'luau'; Path = 'addons/luau/movement'; Version = '0.1.0'; Shared = 'shared/src'; Suite = 'movement-abi-v2'; State = 'current'
           Sources = @('addon.luau') }
    )

    Experiences = @(
        @{ Id = 'movement'; Path = 'experiences/movement'; Version = '0.1.0'; GameMode = 'movement'; State = 'current'; SuitePending = 'LIVE-01'; Documentation = 'README.md'
           Addons = @('movement-rust'); Client = @('movement-rust'); Server = @('movement-rust') }
        @{ Id = 'blank'; Path = 'experiences/blank'; Version = '0.1.0'; GameMode = 'none'; State = 'current'; Check = 'CORE-00'
           Suite = 'startup'; Addons = @(); Client = @(); Server = @() }
    )

    # --catalog stays these 10 lines. 'blank' is loaded from its folder, never listed here.
    Catalog = 'movement', 'movement-assemblyscript', 'movement-c', 'movement-c3', 'movement-cpp', 'movement-csharp', 'movement-luau', 'movement-odin', 'movement-rust', 'movement-zig'

    Suites = @(
        # One case per package: the shared worker fixture. Client and server execution is later.
        @{ Id = 'movement-abi-v2'; State = 'current'; Runner = 'worker'; Abi = 2; Cases = @('shared-worker-fixture') }
        # Negative controls run by 'layout' (tools/tests/discovery.ps1).
        @{ Id = 'discovery'; State = 'current'; Runner = 'script'; Cases = @('positive-control', 'extra-member-undeclared', 'extra-member-declared', 'missing-member', 'package-moved-declared', 'package-moved-undeclared', 'second-suite-declared', 'second-suite-undeclared', 'unknown-suite', 'missing-suite', 'missing-source', 'omitted-language', 'duplicate-package', 'duplicate-case', 'unreadable-manifest', 'changed-experience', 'pending-member-early', 'pin-unknown', 'pin-renamed', 'line-endings-fixed', 'large-disk-use', 'failed-receipt-exit-code', 'nested-checkout', 'unknown-addon-cli', 'removed-language', 'member-single-quoted', 'member-path-dependency', 'member-renamed', 'empty-source', 'validation-extra-key', 'extra-source', 'extra-tests-file', 'duplicate-record', 'commands-drift', 'checks-drift', 'test-expected-run', 'test-listed-should-panic', 'test-ignored-extra', 'test-should-panic-extra', 'test-doc-extra', 'test-shared-name', 'test-total-mismatch', 'catalog-arguments', 'catalog-step-failure', 'receipt-missing-tool', 'check-missing-target', 'stale-report', 'diff-unicode-name', 'diff-git-failure', 'result-duplicate', 'result-missing', 'result-unexpected', 'result-none', 'changed-package-input', 'changed-shared-input', 'unrelated-change', 'runtime-key-refresh', 'unknown-package-language', 'layout-inputs-stale', 'stale-failed-receipt', 'catalog-nonzero-exit', 'abi-expected-run', 'abi-case-missing', 'abi-case-extra', 'abi-case-repeated', 'abi-case-reordered', 'abi-list-missing', 'abi-totals-changed', 'abi-guest-not-run', 'abi-guest-failed', 'abi-worker-case-missing', 'abi-worker-case-extra', 'abi-worker-control-only', 'abi-cargo-failed', 'stale-broken-receipt', 'receipt-replaced-whole', 'guest-timeout', 'experience-no-suite', 'experience-both-suites', 'abi-foreign-tests', 'abi-worker-block-missing', 'abi-package-missing', 'receipt-refused-toolchain', 'receipt-refused-abi', 'receipt-refused-startup', 'receipt-refused-world', 'stage1-role-commands-drift', 'stage1-fixture-case-drift') }
        # Stage 1 data fixtures. These do not qualify the live Windows session or either role artifact.
        @{ Id = 'live-role-graph-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('graphs-and-type-only-origins', 'proc-macro-rows-and-origins', 'proc-macro-malformed-row', 'proc-macro-vendored-origin-refused', 'empty-graph', 'truncated-depth', 'forbidden-closure', 'client-control-missing',
               'registry-bevy-refused', 'opposite-role-refused', 'missing-protocol-feature', 'protocol-match', 'protocol-mismatch', 'protocol-missing') }
        @{ Id = 'live-observation-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('positive', 'missing', 'duplicate', 'wrong-tick', 'cross-session', 'wrong-body', 'wrong-epoch', 'reused-clean-process',
               'aliased-clean-process', 'reused-process',
               'hidden-position-leak', 'hidden-contact-cue', 'wrong-owner', 'partial-effect', 'rejoin-cue', 'repeat-contact',
               'bad-number', 'loss', 'missing-loss-accounting', 'wrong-platform') }
        @{ Id = 'live-normalizer-positive'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('matched-process-attempts', 'preserve-recipient-disagreement') }
        @{ Id = 'live-normalizer-negative'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('missing-recipient', 'duplicate-recipient', 'wrong-tick', 'missing-cues', 'dropped', 'different-run',
               'wrong-worker-tick', 'missing-worker', 'wrong-crash-process', 'wrong-clean-process', 'wrong-clean-epoch',
               'reused-clean-process', 'missing-clean-trace', 'different-host-row-session') }
        @{ Id = 'live-performance-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('baseline', 'noFooter', 'writerGap', 'hiddenGap', 'wrongProcess', 'duplicateFrame',
               'withheldPresentation', 'insufficientInput', 'latencyMiss', 'wrongExtent', 'debt', 'slowAuthority', 'headroomMiss',
               'oneSecond', 'exactly99', 'below99', 'unreviewed', 'shortWindow') }
        # Seeded gameplay fixture only. Full transport impairment remains under R4.
        @{ Id = 'live-impairment-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('identity', 'delay', 'loss', 'jitter', 'duplicate', 'reorder', 'combined', 'all-lost',
               'repeat-and-loss-ledger', 'consumer-delivery', 'empty', 'duplicate-input-id', 'invalid-input-id',
               'invalid-seed', 'invalid-threshold', 'negative-delay') }
        @{ Id = 'live-trace-positive'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('disconnect-and-sparse-worker-restart', 'independent-disagreement-preserved',
               'baseline-replay-remains-visible', 'bounded-interruption-prefix-and-fresh-commit',
               'launcher-and-sidecar-without-legacy-receipt', 'native-validator-copies-and-unchanged-state') }
        @{ Id = 'live-trace-negative'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('incomplete-collection', 'wrong-client-attempt', 'missing-worker-footer', 'wrong-worker-pid',
               'wrong-worker-tick', 'missing-launcher-interruption-receipt', 'wrong-interrupted-child-exit', 'uncommitted-prefix',
               'unproven-prefix-gap', 'missing-fresh-commit', 'missing-complete-host-stop', 'missing-view-observation',
               'missing-peer-expiry', 'missing-qualification-row', 'refused-already-exited', 'qualification-wrong-requested-incarnation',
               'qualification-unrelated-tick', 'qualification-wrong-exit', 'unrelated-qualification-in-normal-run', 'launcher-recovery-cites-unrelated-row',
               'native-validator-arming-only', 'native-control-receipt-scope', 'native-control-receipt-host', 'native-validator-unproven-result',
               'native-validator-unrelated-request', 'native-validator-duplicate', 'native-validator-authority-change', 'native-validator-recipient-change') }
        # Pin and rejoin scripts report aggregate results. These fields freeze their source declarations.
        @{ Id = 'live-pin-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           RefusalFragments = @('Incomplete NUL-delimited', 'Missing, conflicted or unsupported', 'Cannot find path',
               'differ from the reviewed source capture', 'differs from the reviewed protocol SHA-256', 'requires verified stage files', 'Schema',
               'Staged input differs', 'changed after verification',
               'Built client artifact differs', 'Staged input differs', 'Unexpected staged contents')
           MovementVectors = @('experiences/movement/experience.toml', 'experiences/movement/shared/profile.toml',
               'experiences/movement/client/profile.toml', 'experiences/movement/server/profile.toml',
               'addons/rust/movement/addon.toml', 'addons/rust/movement/client/profile.toml',
               'addons/rust/movement/server/profile.toml', '.data/exports/addons/rust/movement/addon.wasm') }
        @{ Id = 'live-rejoin-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('crash-rejoin-inside-timeout', 'concurrent-same-player'); DisproofCount = 14 }
        # Standalone fixtures outside the eight-suite aggregate.
        @{ Id = 'live-replacement-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Pass = @('concurrent-matched-observations', 'readback-before-complete-authority-row', 'immediate-replacement-after-append')
           Refused = @('client-process-mismatch', 'host-session-mismatch', 'unrelated-readback-frame', 'replacement-epoch-mismatch',
               'deadline-equality', 'before-retirement', 'wrong-player', 'timeout-is-not-replacement', 'dropped-authority-row',
               'unqualified-authority-footer') }
        @{ Id = 'live-variants-fixture'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Pass = @('immediate-after-crash', 'concurrent-original-exits', 'concurrent-original-cleans')
           Refused = @('late-presentation', 'expired-replacement', 'missing-producer', 'wrong-presentation-process', 'wrong-registry-pin') }
        @{ Id = 'live-offline-fixtures'; State = 'current'; Check = 'LIVE-01'; Runner = 'script'
           Cases = @('graph', 'compare', 'observations', 'trace', 'performance', 'impairment', 'pins', 'rejoin') }
        # S0-4, tools/tests/target.ps1. The first suite needs no toolchain, the second a finished build.
        @{ Id = 'target-source'; State = 'current'; Runner = 'script'; Cases = @('source-names', 'gnu-linker-table', 'linker-arguments', 'linker-no-stack', 'linker-other-stack', 'linker-reads-environment', 'linker-flags-commented', 'gnu-pin', 'gnu-variable', 'unused-exception', 'leftover-install', 'gnu-graph', 'record-intact', 'record-other-pins', 'record-missing-folder', 'record-changed-byte', 'record-deleted-file', 'record-extra-script', 'record-extra-metadata', 'record-hidden-file', 'record-link', 'install-replaces-unrecorded', 'install-keeps-old-on-failure', 'inherited-settings', 'cargo-config-worktree', 'cargo-config-edited', 'cargo-config-uncommitted', 'cargo-config-above', 'cargo-config-home', 'cargo-config-own', 'cargo-config-clone', 'cargo-config-stops-cargo', 'cargo-arguments-unchanged', 'notices-starts-cargo-guarded', 'module-replaced', 'archive-outside-settings', 'csharp-outside-files', 'program-intact', 'program-no-high-entropy', 'program-no-randomization', 'program-no-execute-lost', 'program-other-stack', 'program-gnu-runtime', 'program-stale-gnu-build', 'program-own-library', 'program-microsoft-runtime', 'compile-recorded', 'compile-unrecorded', 'compile-other-pins', 'compile-changed-compiler', 'compile-linked-toolchain', 'compile-changed-wrapper', 'compile-guest-unrecorded', 'result-names-gnu', 'plan-names-gnu', 'cargo-config-argument', 'compile-changed-linker', 'compile-linked-linker', 'result-code-names-gnu', 'cargo-rest-of-line', 'planted-git', 'planted-git-by-name', 'git-in-shared-folder', 'rust-starts-listed', 'rust-start-planted', 'version-refused-toolchain', 'git-missing', 'engine-names-no-commit', 'program-missing-steam', 'program-libraries-beside', 'program-unknown-library', 'program-windows-name-beside', 'program-unusable-library', 'program-imports-outside-file',
                'program-imports-without-size', 'program-imports-high-address', 'program-library-replaced', 'program-library-overwritten',
                'program-library-not-marked', 'program-library-planted', 'program-library-api-set', 'program-library-unimported', 'program-local-folder') }
        @{ Id = 'target-installed'; State = 'current'; Runner = 'script'; Cases = @('installed-files', 'installed-names', 'compiler-host', 'graph', 'graph-steam', 'program-host', 'program-worker') }
        # R0 light controls run by 'consumers' (tools/tests/consumers.ps1).
        @{ Id = 'consumers'; State = 'current'; Runner = 'script'; Cases = @('positive-control', 'register-row-removed', 'register-row-removed-both', 'register-row-duplicated', 'register-disposition-empty', 'register-anchor-broken', 'consumer-new-file', 'consumer-file-deleted', 'consumer-row-removed', 'consumer-note-empty', 'fixture-unowned-file', 'adapter-new-file', 'adapter-decision-empty', 'adapter-api-empty', 'adapter-removed-early', 'adapter-old-kept', 'scenario-unmapped', 'scenario-case-missing', 'scenario-case-repeated', 'scenario-case-incomplete', 'scenario-texts-replaced', 'scenario-texts-swapped', 'scenario-stages-changed', 'scenario-group-changed', 'scenario-number-changed', 'export-added', 'export-renamed', 'built-export-extra', 'built-bytes-differ', 'anchor-removed', 'result-current', 'open-work', 'archive-exposed', 'product-dropped', 'refusal-reason', 'bad-modules', 'fault-01-bundle-tag', 'fault-02-managed-names', 'fault-03-abi-constant', 'fault-04-script-export', 'fault-05-worker-flag', 'fault-06-generic-consumer', 'fault-07-reader-in-addons', 'fault-08-register-source', 'fault-09-register-disposition', 'fault-10-rewrite-kept', 'fault-11-done-with-readme', 'fault-12-rewrite-owner', 'fault-13-heavy-passed', 'fault-14-shim-to-rewrite', 'fault-15-bridge-method', 'fault-16-wasi-import', 'fault-17-register-link', 'fault-18-unprefixed-export', 'fault-19-retired-export', 'fault-20-no-memory', 'build-path-planted', 'commented-anchor', 'scope-narrowed', 'bad-message-weakened', 'failed-receipt', 'hung-program', 'retired-name', 'real-folder-planted', 'real-folder-msys', 'commented-powershell', 'result-name', 'retired-consumer-back', 'retired-consumer-named', 'retired-language-target', 'revision-setting-commented') }
        # R0 built checks run by 'consumers-built' in the HEAVY slot.
        @{ Id = 'consumers-built'; State = 'current'; Runner = 'script'; Cases = @('artifacts-current', 'exports-built', 'no-build-paths', 'startup-catalog', 'startup-worker', 'adapter-bytes', 'validator-refuses') }
        # CORE-00, from S0-8, its review and S0-7-protections. These lists are the only count.
        @{ Id = 'startup'; State = 'current'; Check = 'CORE-00'; Runner = 'startup'
           Pass = @('blank', 'catalog-list', 'catalog-movement', 'catalog-movement-rust', 'catalog-movement-c', 'catalog-movement-cpp', 'catalog-movement-zig', 'catalog-movement-odin', 'catalog-movement-c3', 'catalog-movement-assemblyscript', 'catalog-movement-csharp', 'catalog-movement-luau', 'catalog-elsewhere', 'catalog-blank', 'no-guest-runtime', 'manifest-at-limit')
           Refused = @('unknown-experience', 'unknown-mode', 'empty-mode', 'missing-mode', 'mode-mismatch', 'absent-addon', 'undeclared-addon', 'unused-addon', 'wrong-realm', 'missing-profile', 'reserved-id', 'duplicate-id', 'guest-required', 'missing-argument', 'unknown-argument', 'catalog-unknown', 'catalog-blank-elsewhere', 'manifest-oversized', 'linked-package')
           Control = @('fallback-movement', 'leftover-process', 'leftover-grandchild', 'guest-runtime', 'catalog-changed') }
        # 0A: 24 rule cases, 6 outside checks, 5 controls (S0-6).
        @{ Id = 'world'; State = 'current'; Check = '0A'; Runner = 'world'; Cases = @('0A-W01', '0A-W02', '0A-W03', '0A-W04', '0A-W05', '0A-W06', '0A-W07', '0A-W08', '0A-W09', '0A-W10', '0A-W11', '0A-W12', '0A-W13', '0A-W14', '0A-W15', '0A-W16', '0A-W17', '0A-W18', '0A-W19', '0A-W20', '0A-W21', '0A-W22', '0A-W23', '0A-W24', '0A-P1', '0A-P2', '0A-P3', '0A-P4', '0A-G1', '0A-M1', '0A-N1', '0A-N2', '0A-N3', '0A-N4', '0A-N5') }
        # 0B-REF: V and R run in every guest. N, A to E and checkpoint case K1 are worker tests.
        @{ Id = 'worker-abi'; State = 'current'; Check = '0B-REF'; Runner = 'worker'; Cases = @('V1', 'V2', 'V3', 'V4', 'V5', 'V6', 'V7', 'V8', 'V9', 'V10', 'V11', 'V12', 'V13', 'V14', 'V15', 'V16', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'R8', 'R9', 'R10', 'R11', 'R12', 'R13', 'R14', 'R15', 'R16', 'R17', 'R18', 'R19', 'R20', 'R21', 'R22', 'R23', 'R24', 'R25', 'R26', 'R27', 'R28', 'R29', 'R30', 'R31', 'R32', 'R33', 'R34', 'R35', 'N1', 'N2', 'N3', 'N4', 'N5', 'N6', 'N7', 'N8', 'A1', 'A2', 'A3', 'B1', 'B2', 'B3', 'B4', 'B5', 'B6', 'C1', 'C2', 'C3', 'C4', 'C5', 'C6', 'D1', 'D2', 'D3', 'D4', 'D5', 'D6', 'D7', 'E1', 'E2', 'E3', 'E4', 'K1') }
    )

    # Reference only, empty: the plan assigns no stable operation ID to the movement exchange yet.
    Operations = @()

    # xmake's command list and the launcher's ValidateSet, compared by 'layout'.
    Commands = @{
        Xmake = 'setup', 'doctor', 'list', 'build', 'build-client', 'build-server', 'build-incompatible-client', 'play-client', 'play-server', 'role-graph', 'live-session',
            'live-stage', 'live-pin-snapshot', 'live-pin-verify', 'live-project-identity', 'live-pin-capture',
            'live-normalize', 'live-compare', 'live-performance', 'live-frames',
            'test-live-graph', 'test-live-compare', 'test-live-observations', 'test-live-performance',
            'test-live-impairment', 'test-live-pins', 'test-live-rejoin', 'test-live-replacement', 'test-live-variants', 'test-live-trace', 'test-live-fixtures',
            'test', 'run', 'catalog', 'addons', 'check', 'check-addon', 'prepare-csharp', 'test-validation-lifecycle',
            'website', 'layout', 'consumers', 'consumers-built', 'abi', 'target', 'world', 'startup', 'run-history', 'upstream', 'stale'
        XmakeLinux = 'setup', 'doctor', 'role-graph', 'build-server', 'build-worker', 'test-server', 'test-worker', 'test-world',
            'check-rust-worker', 'startup-blank'
        Launcher = 'setup', 'doctor', 'list', 'build', 'build-client', 'build-server', 'build-incompatible-client', 'play-client', 'play-server', 'role-graph', 'live-normalize', 'test', 'addons', 'check', 'check-addon', 'website',
            'layout', 'consumers', 'consumers-built', 'abi', 'target', 'world', 'startup', 'stale'
    }

    LiveSessionModes = @('Full', 'EarlyMovement', 'RejoinVariant', 'Protocol')

    # EN3 cases under the server feature. The default Cargo inventory below omits this module.
    ServerSessionUnitTests = @(
        'server::sessions::stop::tests::cold_host_stays_idle_without_live_installation'
        'server::sessions::stop::tests::headless_host_catches_up_without_losing_ticks_and_closes_once'
        'server::sessions::stop::tests::operator_stop_requires_closed_session_transport_and_clean_worker'
    )

    # Server-only authority case names for inventory. Daybreak owns their execution and verdicts.
    ServerAuthorityUnitTests = @(
        'server::authority::tests::all_eight_grants_mask_inputs_and_validate_replies'
        'server::authority::tests::mask_five_matches_independent_v9_wire_positions'
        'server::authority::tests::every_bad_reply_word_is_atomic'
        'server::authority::tests::duplicate_commit_and_second_prepare_do_not_repeat_movement'
        'server::authority::tests::revocation_between_prepare_and_decide_discards_reply'
        'server::authority::tests::late_reply_and_worker_restart_do_not_commit'
        'server::authority::tests::grants_missing_denied_unknown_refused_addition_waits_for_collect'
        'server::authority::tests::input_window_delivery_and_changed_duplicates_refuse'
        'server::authority::tests::control_is_stable_order_and_missing_movement_is_neutral'
        'server::authority::tests::bounded_queue_and_counter_overflow_fail_closed'
        'server::authority::tests::disconnect_invalidates_pending_and_control'
        'server::authority::tests::package_request_is_a_ceiling_on_policy_restoration'
        'server::authority::tests::wrong_reply_envelope_cannot_cancel_valid_pending_work'
        'server::authority::tests::rejoin_preserves_player_and_retires_old_input_epoch'
        'server::authority::tests::protocol_approval_requires_matching_nonzero_identity_and_schema'
        'server::authority::tests::installer_never_infers_package_requests_from_policy'
        'server::authority::tests::duplicate_still_requires_the_declared_delivery_channel'
        'server::authority::tests::worker_generation_renewal_preserves_network_epoch_and_rejects_old_reply'
        'server::authority::tests::staged_motion_and_counter_plan_rejects_second_part_without_partial_commit'
    )

    # Keyed by the default test binary Cargo names; a repeated name must run that many times.
    # Names come from source, not from the plan. Compare them with the N0 report.
    UnitTests = @{
        wreckshop_dotnet_pack = @(
            'bundle::tests::encodes_the_envelope_byte_for_byte'
            'bundle::tests::refuses_what_the_loader_would_refuse'
            'bundle::tests::refuses_an_oversized_bundle'
            'check::tests::accepts_the_whole_mono_abi'
            'check::tests::refuses_a_missing_export'
            'check::tests::refuses_an_extra_export'
            'check::tests::refuses_a_wrong_export_signature'
            'check::tests::refuses_a_wrong_import'
            'check::tests::refuses_wrong_memory_limits'
            'check::tests::refuses_a_start_function'
            'check::tests::refuses_a_missing_changed_or_reordered_framework'
            'check::tests::refuses_truncated_and_oversized_modules'
            'check::tests::accepts_the_matching_bundle'
            'check::tests::refuses_a_missing_changed_or_reordered_assembly'
            'check::tests::refuses_a_truncated_bundle'
            'check::tests::refuses_a_wrong_tag_version_and_padding'
            'check::tests::refuses_an_oversized_bundle'
            'image::tests::packs_a_small_module_to_the_expected_bytes'
            'image::tests::updates_an_existing_data_count'
            'image::tests::refuses_another_import_count'
            'image::tests::refuses_a_missing_marker'
            'image::tests::refuses_a_marker_with_another_body'
            'image::tests::refuses_truncated_and_foreign_files'
            'image::tests::refuses_an_oversized_module'
            'image::tests::accepts_only_plain_assembly_names'
            'image::tests::refuses_too_many_sections'
            'check::tests::escapes_a_name_from_the_input'
            'files::tests::read_stops_past_the_limit'
            'files::tests::lists_no_more_than_the_limit'
            'files::tests::skips_a_link'
            'output::tests::removes_only_the_failed_output_it_created'
            'tests::refuses_an_argument_that_is_not_unicode'
        )
        wreckshop = @(
            'runtime::bindings::live::tests::wire_vectors'
            'runtime::bindings::live::tests::split_and_join'
            'runtime::bindings::live::tests::invalid_frames'
            'runtime::bindings::live::tests::session_order'
            'runtime::bindings::live::tests::correlation_and_expiry'
            'runtime::bindings::live::tests::movement_session_vectors'
            'runtime::bindings::live::tests::movement_session_stream_boundaries'
            'shared::diagnostics::tests::paired_stall_records_and_reconciles_tick_debt'
            'shared::diagnostics::tests::stalled_writer_reports_lost_range_without_changing_outcomes'
            'shared::physics::lane::tests::lane_and_rapier_use_the_expected_sixty_hertz_period'
            'shared::physics::lane::tests::unregistered_rapier_buffers_retain_all_ten_thousand_crossings'
            'shared::physics::lane::tests::registered_rapier_buffers_release_all_ten_thousand_crossings'
            'shared::physics::lane::tests::disabling_the_kinematic_static_pair_prevents_both_edges'
            'shared::physics::lane::tests::restoring_an_overlap_suppresses_entry_but_preserves_exit'
            'shared::physics::lane::tests::accepted_directions_are_single_steps_clamped_at_both_ends'
            'shared::physics::lane::tests::message_maintenance_clears_each_buffer_in_both_dimensions'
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
            'runtime::addon_host::tests::live_project_selects_only_requested_export'
            'runtime::addon_host::tests::live_project_requires_both_realms_and_exact_rust_dependency'
            'runtime::addon_host::tests::definition_reads_stop_one_byte_past_the_limit'
            'runtime::addon_host::tests::ids_and_values_cannot_forge_output_lines'
            'runtime::addon_host::tests::opened_catalog_answers_blank_from_itself'
            'runtime::addon_host::tests::unreadable_entries_are_refused_by_name'
            'runtime::startup::tests::session_is_entered_and_left_once'
            'runtime::startup::tests::one_session_exists_while_open_and_none_after'
            'runtime::startup::tests::a_leaked_session_entity_is_counted'
            'runtime::startup::tests::a_task_in_each_global_pool_is_found'
            'runtime::startup::tests::an_unfinished_worker_task_is_found'
            'runtime::startup::tests::an_unfinished_main_thread_task_is_found'
            'runtime::startup::tests::an_unfinished_task_tied_to_a_worker_is_found'
            'runtime::startup::tests::an_unfinished_thread_executor_task_is_found'
            'runtime::startup::tests::a_task_cancelled_before_it_ran_counts_until_its_values_drop'
            'runtime::startup::tests::a_task_that_ends_within_the_limit_passes'
        )
        # game/runtime/addon-worker/tests/cli.rs
        cli = @(
            'a_failed_check_ends_the_worker_with_an_error'
        )
        wreckshop_worker = @(
            'bindings::live::tests::wire_vectors'
            'bindings::live::tests::split_and_join'
            'bindings::live::tests::invalid_frames'
            'bindings::live::tests::session_order'
            'bindings::live::tests::correlation_and_expiry'
            'bindings::live::tests::movement_session_vectors'
            'bindings::live::tests::movement_session_stream_boundaries'
            'tests::accepts_an_empty_wasm_module'
            'tests::rejects_invalid_or_oversized_input'
            'check::tests::the_command_runs_the_cases_for_a_direct_guest'
            'check::tests::the_command_runs_the_cases_for_a_script_guest'
            'check::tests::the_command_checks_the_managed_counters'
            'check::tests::refuses_an_extra_export'
            'check::tests::direct_guests_cannot_import_host_functions'
            'check::tests::runtime_imports_are_limited_to_the_selected_profile'
            'check::tests::refuses_a_guest_with_other_export_names'
            'check::tests::direct_guests_declare_exactly_one_page'
            'check::tests::rejects_excess_memory_and_incomplete_exchange_buffers'
            'check::tests::separate_stores_do_not_share_memory_or_fuel'
            'check::cases::tests::the_list_holds_every_case_once_and_in_order'
            'check::cases::tests::a_correct_guest_passes_all_86_exchanges'
            'check::cases::tests::records_have_the_exact_little_endian_bytes'
            'check::cases::tests::each_refusal_is_one_word_away_from_an_accepted_request'
            'check::cases::tests::each_refusal_catches_a_gap_that_no_other_case_catches'
            'check::cases::tests::accepted_cases_catch_guests_that_refuse_too_much'
            'check::cases::tests::every_word_of_the_reply_is_compared'
            'check::cases::tests::n1_a_reply_in_request_order_fails'
            'check::cases::tests::n2_a_reply_that_claims_every_action_fails_for_seven_masks'
            'check::cases::tests::n3_a_step_counter_that_stands_still_fails'
            'check::cases::tests::n4_a_guest_that_accepts_everything_fails'
            'check::cases::tests::n5_a_guest_that_declines_everything_fails'
            'check::cases::tests::n6_a_refusal_that_changes_one_byte_ends_the_guest'
            'check::cases::tests::n7_a_wrong_return_length_ends_the_guest'
            'check::cases::tests::n8_a_missing_or_repeated_case_fails_the_count'
            'check::cases::tests::a_refusal_that_moves_private_state_fails_the_next_reply'
            'check::cases::tests::a_fresh_guest_from_the_same_module_replaces_a_faulted_one'
            'check::cases::tests::a1_each_mask_gets_its_own_reply'
            'check::cases::tests::a2_an_input_without_its_grant_is_refused'
            'check::cases::tests::a3_an_unknown_permission_bit_is_refused'
            'check::cases::tests::b1_values_just_outside_a_field_are_refused'
            'check::cases::tests::b2_a_refusal_leaves_every_byte_unchanged'
            'check::cases::tests::b3_the_step_counter_never_wraps'
            'check::cases::tests::b5_a_failed_case_discards_only_its_own_guest'
            'check::cases::tests::b4_the_whole_exchange_buffer_must_fit'
            'check::cases::tests::b6_module_input_stops_one_byte_past_64_mib'
            'check::checkpoint::k1_a_peer_and_a_replacement_continue_after_another_guest_fails'
            'check::checkpoint::k1_control_a_counter_kept_in_the_guest_is_lost_on_rebuild'
            'check::faults::c1_an_epoch_deadline_stops_a_looping_guest'
            'check::faults::c1_control_without_a_deadline_the_loop_ends_on_fuel'
            'check::faults::c1_a_guest_keeps_its_deadline_after_its_runtime_is_dropped'
            'check::faults::c2_zero_fuel_stops_a_warm_call'
            'check::faults::c3_an_expired_deadline_stops_a_call'
            'check::faults::c4_looping_setup_code_is_bounded'
            'check::faults::c5_every_setup_call_has_its_own_fuel'
            'check::faults::c5_a_warm_call_gets_the_gameplay_fuel_only'
            'check::faults::c6_a_looping_load_ends_on_its_own_budget'
            'check::faults::d1_a_direct_guest_declares_exactly_one_page'
            'check::faults::d2_memory_cannot_grow_past_one_page'
            'check::faults::d2_control_growth_succeeds_under_a_two_page_limit'
            'check::faults::d2_luau_memory_grows_to_its_limit_and_no_further'
            'check::faults::d2_csharp_memory_grows_to_its_limit_and_no_further'
            'check::faults::d3_a_direct_guest_imports_nothing'
            'check::faults::d4_exports_and_signatures_must_match_exactly'
            'check::faults::d5_shared_wide_and_second_memories_are_refused'
            'check::faults::d6_tables_are_limited_in_number_and_size'
            'check::faults::d7_interpreter_imports_match_the_profile_and_signature'
            'check::faults::e1_a_trap_drops_only_the_faulted_store'
            'check::faults::e1_control_a_kept_store_carries_on_after_a_trap'
            'check::faults::e2_fuel_and_deadline_faults_drop_only_their_store'
            'check::faults::e3_altered_requests_and_bad_lengths_drop_only_their_store'
            'check::faults::e3_control_a_clean_refusal_keeps_the_guest'
            'check::faults::e4_a_rebuilt_guest_starts_fresh'
            'unwind::guest_stack_overflow_stops_its_guest_and_the_peer_answers'
            'unwind::control_the_stack_limit_decides_where_recursion_stops'
            'unwind::host_panic_is_caught_and_the_peer_answers'
            'unwind::control_an_uncaught_host_panic_ends_its_thread'
        )
        # The package's own unit tests, then its tests/world.rs.
        wreckshop_world = @(
            'registry::tests::w10_each_wrong_field_is_named'
            'registry::tests::w16_last_generation_retires_its_slot'
            'world::tests::w17_shutdown_joins_threads_and_drops_the_world_once'
        )
        world = @(
            'w01_child_pose_follows_its_parent'
            'w02_rotated_parent_turns_forward_to_negative_x'
            'w03_cycle_changes_nothing'
            'w04_self_parent_changes_nothing'
            'w05_detach_before_any_update_keeps_the_world_pose'
            'w06_detach_keeps_position_and_rotation'
            'w07_destroying_a_parent_is_refused'
            'w08_destroyed_slot_is_reused_with_a_new_generation'
            'w09_old_handle_is_refused_by_every_operation'
            'w11_invalid_create_adds_nothing'
            'w12_snapshot_holds_only_live_objects'
            'w13_restore_uses_a_new_epoch'
            'w14_invalid_snapshot_is_refused'
            'w15_first_difference_names_the_line'
            'w18_detach_from_a_zero_scale_parent_is_refused'
            'w19_detach_that_overflows_is_refused'
            'w20_detach_without_a_parent_is_refused'
            'w21_invalid_move_changes_nothing'
            'w22_reparent_event_names_child_and_parent'
            'w23_detach_of_a_sheared_pose_is_refused'
            'w24_detach_from_an_unequal_scale_keeps_an_unsheared_pose'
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
        @{ Id = 'workspace/baseline';              State = 'pending'; Check = 'N0' }
        @{ Id = 'workspace/consumers';             State = 'current'; Check = 'R0' }
        @{ Id = 'workspace/consumers-built';       State = 'current'; Check = 'R0' }
        @{ Id = 'game/platform/world';             State = 'current'; Check = '0A' }
        @{ Id = 'experiences/blank/startup';       State = 'current'; Check = 'CORE-00' }
        @{ Id = 'game/runtime/addon-worker/abi';   State = 'current'; Check = '0B-REF' }
        @{ Id = 'game/platform/client';            State = 'pending' }
        @{ Id = 'game/platform/server';            State = 'pending' }
        @{ Id = 'experiences/movement/multiplayer'; State = 'current'; Check = 'LIVE-01' }
    )

    # Required files that must exist and hold content.
    Files = @(
        'xmake.lua', 'tools/xmake.ps1', 'tools/website/build.ps1',
        'editor/README.md', 'markdowns/plan/README.md', 'markdowns/team.md',
        'documents/index.md', 'documents/guides/check-an-addon.md',
        'website/astro.config.mjs', 'website/src/content.config.ts', 'website/package-lock.json',
        'game/main.rs', 'game/client/mod.rs', 'game/shared/mod.rs', 'game/server/mod.rs',
        'game/runtime/mod.rs', 'game/runtime/addon-host/mod.rs', 'game/runtime/bindings/mod.rs',
        'game/runtime/launch/mod.rs', 'game/runtime/startup.rs', 'game/server/sessions/mod.rs', 'experiences/blank/tests/expected/startup.txt',
        'game/runtime/addon-worker/src/main.rs', 'game/runtime/addon-worker/src/check.rs',
        'sdk/abi/abi.h', 'sdk/languages/csharp/Bridge.cs', 'sdk/languages/csharp/Tick.cs',
        'sdk/languages/csharp/Wreck.Managed.Sdk.csproj', 'sdk/runtimes/dotnet/reactor.c',
        'sdk/runtimes/luau/adapter.cpp',
        'tools/workspace.ps1', 'tools/cargo.ps1', 'tools/wreckshop.ps1',
        'tools/consumers.ps1', 'tools/consumers-artifacts.ps1', 'tools/tests/consumers.ps1', 'tools/tests/consumers.psd1', 'tools/tests/consumers-built.ps1',
        'tools/discovery.ps1', 'tools/runs.ps1', 'tools/retention.ps1', 'tools/tests/discovery.ps1', 'tools/tests/abi.ps1',
        'tools/tests/target.ps1', 'tools/windows/target.ps1', 'tools/windows/toolchain.ps1',
        'tools/tests/world.ps1', 'game/shared/world/tests/expected/world.txt',
        'tools/tests/startup.ps1', 'tools/tests/ProcessTree.cs',
        'tools/live/roles.ps1', 'tools/live/graph.ps1', 'tools/live/session.ps1', 'tools/live/session/protocol-run.ps1', 'tools/live/session/protocol.ps1',
        'tools/live/observations.ps1', 'tools/tests/multiplayer/graph-cases.ps1',
        'tools/tests/multiplayer/expected.psd1', 'tools/tests/multiplayer/compare.ps1', 'tools/tests/multiplayer/compare-cases.ps1', 'tools/tests/multiplayer/observations.ps1',
        'tools/live/stage.ps1', 'tools/live/performance.ps1', 'tools/tests/multiplayer/performance-cases.ps1',
        'tools/tests/multiplayer/impairment.ps1', 'tools/tests/multiplayer/impairment-cases.ps1',
        'tools/live/pins.ps1', 'tools/live/trace.ps1', 'tools/tests/multiplayer/frames.ps1',
        'tools/live/scenarios/rejoin.ps1', 'tools/live/scenarios/rejoin-variants.psd1',
        'tools/tests/multiplayer/pins-cases.ps1', 'tools/tests/multiplayer/rejoin-cases.ps1',
        'tools/tests/multiplayer/trace-cases.ps1', 'tools/tests/multiplayer/runner-cases.ps1',
        'tools/tests/multiplayer/replacement-cases.ps1', 'tools/tests/multiplayer/variants-cases.ps1',
        'tools/linux/bootstrap.sh', 'tools/linux/setup.ps1', 'tools/linux/cpu.ps1'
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
