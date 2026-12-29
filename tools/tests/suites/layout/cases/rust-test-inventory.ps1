#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

. "$PSScriptRoot/../rust-inventory.ps1"
$inventory = Get-Inventory
$serverTestSources = @(
    @{ File = 'game/server/simulation/mod.rs'; Module = 'server::simulation::step_control'; Cases = $inventory.ServerSimulationUnitTests }
    @{ File = 'game/server/sessions/presentation.rs'; Module = 'server::sessions::presentation::tests'; Cases = $inventory.ServerSessionPresentationUnitTests; InlineModules = 'tests' }
    @{ File = 'game/server/authority/presentation.rs'; Module = 'server::authority::presentation::tests'; Cases = $inventory.ServerAuthorityPresentationUnitTests; InlineModules = 'tests' }
    @{ File = 'game/server/live/observations.rs'; Module = 'server::live::observations'; Cases = $inventory.ServerLivePresentationUnitTests; RootTests = $true }
    @{ File = 'game/runtime/launch/contact_denial_startup.rs'; Module = 'runtime::launch::contact_denial_startup::tests'; Cases = $inventory.WindowsContactDenialStartupUnitTests; InlineModules = 'tests' }
    @{ File = 'game/client/play/peer_observation.rs'; Module = 'client::play::peer_observation::tests'; Cases = $inventory.WindowsClientPeerObservationUnitTests; InlineModules = 'tests' }
    @{ File = 'game/shared/diagnostics/wire.rs'; Module = 'shared::diagnostics::wire::peer_wire_tests'; Cases = $inventory.SharedPeerWireUnitTests; InlineModules = 'peer_wire_tests' }
    @{ File = 'game/client/play/input.rs'; Module = 'client::play::input::load_witness_tests'; Cases = $inventory.WindowsClientScriptLoadWitnessUnitTests; InlineModules = 'load_witness_tests' }
    @{ File = 'game/shared/diagnostics/wire.rs'; Module = 'shared::diagnostics::wire::script_load_wire_tests'; Cases = $inventory.WindowsSharedScriptLoadWireUnitTests; InlineModules = 'script_load_wire_tests' }
    @{ File = 'game/server/sessions/stop.rs'; Module = 'server::sessions::stop::tests'; Cases = $inventory.ServerSessionUnitTests }
    @{ File = 'game/server/authority/tests.rs'; Module = 'server::authority::tests'; Cases = $inventory.ServerAuthorityUnitTests }
    @{ File = 'game/server/authority/protocol_diagnostics.rs'; Module = 'server::authority::protocol_diagnostics::tests'; Cases = $inventory.ServerProtocolDiagnosticUnitTests }
    @{ File = 'game/server/authority/control_files.rs'; Module = 'server::authority::control_files::tests'; Cases = $inventory.ServerControlFileUnitTests }
    @{ File = 'game/server/authority/control_file_lifecycle_tests.rs'; Module = 'server::authority::control_files::lifecycle_tests'; Cases = $inventory.WindowsServerControlFileLifecycleUnitTests }
    @{ File = 'game/server/live/construction.rs'; Module = 'server::authority::controls::construction::tests'; Cases = $inventory.WindowsServerRestorationJobUnitTests }
    @{ File = 'game/server/live/mod.rs'; Module = 'server::live::shutdown_tests'; Cases = $inventory.WindowsServerRestorationStopUnitTests }
    @{ File = 'game/server/authority/controls.rs'; Module = 'server::authority::controls::restoration::tests'; Cases = $inventory.WindowsServerRestorationAdapterUnitTests; InlineModules = 'restoration', 'tests' }
    @{ File = 'game/server/authority/controls.rs'; Module = 'server::authority::controls::adapter_timing_tests'; Cases = $inventory.WindowsServerAdapterTimingUnitTests; InlineModules = 'adapter_timing_tests' }
    @{ File = 'game/server/live/timing.rs'; Module = 'server::live::timing::tests'; Cases = $inventory.WindowsServerFirstFenceTimingUnitTests; InlineModules = 'tests'; ExpectedPanic = 'rejects_origin_without_a_committed_tick' }
    @{ File = 'game/server/simulation/solve_probe.rs'; Module = 'server::simulation::solve_probe::tests'; Cases = $inventory.WindowsServerFirstFenceSolveProbeUnitTests; InlineModules = 'tests' }
    @{ File = 'game/server/authority/peer_timing.rs'; Module = 'server::authority::peer_timing::tests'; Cases = $inventory.WindowsServerPeerTimingUnitTests; InlineModules = 'tests' }
    @{ File = 'game/server/authority/peer_timing.rs'; Module = 'server::authority::peer_timing::native_tests'; Cases = $inventory.WindowsServerNativeTimingUnitTests; InlineModules = 'native_tests' }
)
foreach ($source in $serverTestSources) {
    Assert-SourceFile $source.File
    $testSource = Get-Content -LiteralPath "$root/$($source.File)" -Raw
    $testIndent = '[ \t]*'
    if ($source.RootTests) { $testIndent = '' }
    if ($source.InlineModules) {
        # Follow rustfmt's module indentation so tests in sibling modules cannot enter this inventory.
        $indent = ''
        foreach ($module in $source.InlineModules) {
            $pattern = '(?ms)^' + $indent + 'mod ' + [regex]::Escape($module) +
                '[ \t]*\{[ \t]*\r?\n(?<body>.*?)^' + $indent + '\}[ \t]*\r?$'
            $modules = [regex]::Matches($testSource, $pattern)
            if ($modules.Count -ne 1) { throw "$($source.File) lacks one inline module $module for $($source.Module)" }
            $testSource = $modules[0].Groups['body'].Value
            $indent += '    '
        }
        $testIndent = $indent
    }
    $cases = @(Read-RustInventoryCases $testSource $testIndent $source)
    $problems = @(Compare-Cases $source.Cases $cases)
    if ($problems) { throw "$($source.File) test inventory differs:`n$($problems -join "`n")" }
}

# Every scoped server inventory must appear in the Windows selector table.
$launcherText = Get-Content -LiteralPath "$root/tools/wreckshop.ps1" -Raw
$table = [regex]::Match($launcherText, '(?ms)^    \$serverGroups = \[ordered\]@\{\r?\n(.*?)^    \}\r?$').Groups[1].Value
$selectedModules = @([regex]::Matches($table, "= '(server::[a-zA-Z0-9_:]+)::'") |
    ForEach-Object { $_.Groups[1].Value })
$serverModules = @($serverTestSources | Where-Object Module -clike 'server::*' | ForEach-Object Module)
$problems = @(Compare-Cases $serverModules $selectedModules)
if ($problems) { throw "Windows server test selectors differ: $($problems -join ', ')" }
