# The engine test suites. `--suite=<name> engine-suite` takes nothing but a name from here.
#   Manifest  The engine workspace, always under engine/.
#   Lock      SHA-256 of the lock file for it, tools/engine/locks/<the same path>/Cargo.lock.
#   Cargo     The Cargo command. suites.ps1 adds --offline, --locked, the manifest and the settings.
#   Test      Arguments for the test programs.
#   Patch     Use our local engines for the crates in the root [patch.crates-io] rows.
#   Debug     Small debug information. Rapier's test program is too large to start with all of it.
#   Wasi      Needs the libraries from `--engine-tests setup`.
#   Minutes   The whole process tree is ended after this time.
#   Names     SHA-256 of the list of tests, tools/engine/names/<suite>.tsv: program, name, ok or ignored. It was made
#             from the source and from runs before the LLVM toolchain. Never change it to fit a run.
#             The names hold line numbers, so they fit only the engine trees they were made for. The bevy list needs
#             the WRECKSHOP patch to bevy_tasks/src/thread_executor.rs: without it that example is on line 12, not 13.
@{
    'bevy' = @{
        Subject = 'engine/bevy/patched'
        Manifest = 'engine/bevy/Cargo.toml'
        Lock = 'A34B7F68DB400F746F746DB33220E4DE20B5C6D331D7871DB8E3D8BBE54E2C41'
        Cargo = 'test', '--no-fail-fast', '-p', 'bevy_math', '-p', 'bevy_mesh', '-p', 'bevy_reflect', '-p', 'bevy_ecs',
            '-p', 'bevy_transform', '-p', 'bevy_tasks', '--features',
            'bevy_tasks/multi_threaded,bevy_ecs/multi_threaded,bevy_transform/multi_threaded,bevy_asset/multi_threaded,bevy_ecs/serialize,bevy_mesh/serialize'
        Test = @(); Patch = $false; Debug = $false; Wasi = $false; Minutes = 60; Names = '3B3513CAAC1869114ACB68DB45DBC93A7187215AC56F96862859A14827368DB8'
    }
    'bevy-render' = @{
        Subject = 'engine/bevy/render'
        Manifest = 'engine/bevy/Cargo.toml'
        Lock = 'A34B7F68DB400F746F746DB33220E4DE20B5C6D331D7871DB8E3D8BBE54E2C41'
        Cargo = 'build', '-p', 'bevy_render', '--features', 'bevy_render/multi_threaded,bevy_ecs/multi_threaded,bevy_asset/multi_threaded'
        Test = @(); Patch = $false; Debug = $false; Wasi = $false; Minutes = 15; Names = 'none'
    }
    'rapier3d' = @{
        Subject = 'engine/rapier/3d'
        Manifest = 'engine/rapier/bindings/bevy_rapier/Cargo.toml'
        Lock = 'B44841103E61456AD719BC5EB201AE3AB8FA398939353624D48ACDABD7A85EA7'
        Cargo = 'test', '--no-fail-fast', '-p', 'bevy_rapier3d', '--features', 'bevy/multi_threaded'
        Test = @(); Patch = $true; Debug = $true; Wasi = $false; Minutes = 40; Names = '7A8098EBF844B7F7B2B4ED17F772553EFDD2E7278ACE0D33F0D8C45BCBC7DC59'
    }
    'rapier2d' = @{
        Subject = 'engine/rapier/2d'
        Manifest = 'engine/rapier/bindings/bevy_rapier/Cargo.toml'
        Lock = 'B44841103E61456AD719BC5EB201AE3AB8FA398939353624D48ACDABD7A85EA7'
        Cargo = 'test', '--no-fail-fast', '-p', 'bevy_rapier2d', '--features', 'bevy/multi_threaded'
        Test = @(); Patch = $true; Debug = $true; Wasi = $false; Minutes = 40; Names = 'D18233721CDE738DE213723D625EFE8AFA45333E5A608DBB06C6A5984291D892'
    }
    'replicon' = @{
        Subject = 'engine/bevy_replicon/core'
        Manifest = 'engine/bevy_replicon/Cargo.toml'
        Lock = '4C2B0A4552FF53BA6A2E3D38C75765EC4FE9401D498EA38451743D2CE9247424'
        Cargo = 'test', '--no-fail-fast', '-p', 'bevy_replicon', '--all-features', '--features', 'bevy/multi_threaded'
        Test = @(); Patch = $true; Debug = $false; Wasi = $false; Minutes = 30; Names = '0FD3B79FDC67394E6FBA3CAD5AB85AC0B6BBB41572228A69A60C051AE47629C7'
    }
    'lightyear' = @{
        Subject = 'engine/lightyear/patched'
        Manifest = 'engine/lightyear/Cargo.toml'
        Lock = 'CCF9E6DB5BE0DD9E4B36900E4229596DCC76FCF1E9347E8ECB67CC765E115167'
        Cargo = 'test', '--no-fail-fast',
            '-p', 'lightyear', '-p', 'lightyear_crossbeam', '-p', 'lightyear_link', '-p', 'lightyear_udp', '-p', 'lightyear_websocket',
            '-p', 'lightyear_webtransport', '-p', 'lightyear_connection', '-p', 'lightyear_p2p', '-p', 'lightyear_raw_connection',
            '-p', 'lightyear_netcode', '-p', 'lightyear_core', '-p', 'lightyear_sync', '-p', 'lightyear_utils',
            '-p', 'lightyear_frame_interpolation', '-p', 'lightyear_inputs', '-p', 'lightyear_inputs_native', '-p', 'lightyear_inputs_bei',
            '-p', 'lightyear_deterministic_replication', '-p', 'lightyear_replication', '-p', 'lightyear_prediction',
            '-p', 'lightyear_interpolation', '-p', 'lightyear_serde', '-p', 'lightyear_transport', '-p', 'lightyear_messages', '-p', 'lightyear_tools',
            '--features', 'lightyear/udp,lightyear/netcode,lightyear_udp/server,lightyear_udp/p2p,lightyear_udp/lobby,lightyear_transport/compression_lz4,lightyear_deterministic_replication/p2p,lightyear_inputs_bei/client,lightyear_websocket/server,lightyear_webtransport/server,lightyear_webtransport/client,lightyear_tools/cli,lightyear_inputs/prediction'
        Test = @('--test-threads=1'); Patch = $true; Debug = $false; Wasi = $false; Minutes = 30; Names = '2B2D89E4A9E85E1CAB008DBCD164922F0C8CF4BBDD05158A557B2094B4ADE8AA'
    }
    'lightyear-tests' = @{
        Subject = 'engine/lightyear/tests'
        Manifest = 'engine/lightyear/Cargo.toml'
        Lock = 'CCF9E6DB5BE0DD9E4B36900E4229596DCC76FCF1E9347E8ECB67CC765E115167'
        Cargo = 'test', '--no-fail-fast', '-p', 'lightyear_tests', '--no-default-features',
            '--features', 'std,test_utils,p2p,p2p_websocket,p2p_webtransport,webtransport'
        Test = @('--test-threads=1'); Patch = $true; Debug = $false; Wasi = $false; Minutes = 30; Names = '5C0C099FBB53F2B0430C233E499F4EFE3E98E57AAC0C7ACF8B50F854748A2D31'
    }
    'wasmtime' = @{
        Subject = 'engine/wasmtime/library'
        Manifest = 'engine/wasmtime/Cargo.toml'
        Lock = 'A14AF05EC4DCB5285F7ADC968D232A08614A664DE8FE49583E82A86F4C5A7E99'
        Cargo = 'test', '--no-fail-fast', '-p', 'wasmtime'
        Test = @(); Patch = $false; Debug = $false; Wasi = $false; Minutes = 60; Names = '88BDBFB7FD80BB6A44E362359EB38829144D6A3E43A4DD633BE79E8213A343D5'
    }
    'wasmtime-all' = @{
        Subject = 'engine/wasmtime/runtime'
        Manifest = 'engine/wasmtime/Cargo.toml'
        Lock = 'A14AF05EC4DCB5285F7ADC968D232A08614A664DE8FE49583E82A86F4C5A7E99'
        Cargo = 'test', '--no-fail-fast', '-p', 'wasmtime-cli', '--test', 'all'
        Test = @(); Patch = $false; Debug = $false; Wasi = $true; Minutes = 60; Names = 'E51EA542ABBEEFC890CC4479450A600E16191419A2466AB1E6B66D7903A97C14'
    }
    'wasmtime-no-traps' = @{
        Subject = 'engine/wasmtime/no-trap-handlers'
        Manifest = 'engine/wasmtime/Cargo.toml'
        Lock = 'A14AF05EC4DCB5285F7ADC968D232A08614A664DE8FE49583E82A86F4C5A7E99'
        Cargo = 'test', '--no-fail-fast', '-p', 'wasmtime-cli', '--test', 'disable_host_trap_handlers'
        Test = @(); Patch = $false; Debug = $false; Wasi = $true; Minutes = 20; Names = '9F1D4ECCE7EE652EDA0431D9284279D5434E5E38CDA221F745FBEABE52C7DF73'
    }
}
