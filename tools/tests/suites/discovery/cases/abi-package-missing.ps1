#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    New-AbiLauncher $copy
    Edit-File "$copy/tools/wreckshop.ps1" "@('test', '-p', 'wreckshop-worker', '--locked')" "@('test', '--locked')"
    $unexpected = @(foreach ($binary in $inventory.UnitTests.Keys | Where-Object { $_ -cnotin 'wreckshop_worker', 'cli' }) {
        $inventory.UnitTests[$binary] | ForEach-Object { "results: unexpected case ${binary}: $_" }
    })
    $hostCases = @($inventory.SharedPeerWireUnitTests)
    if ($IsWindows) {
        $hostCases += @($inventory.WindowsContactDenialStartupUnitTests) + @($inventory.WindowsClientPeerObservationUnitTests) +
            @($inventory.WindowsClientScriptLoadWitnessUnitTests) + @($inventory.WindowsSharedScriptLoadWireUnitTests)
    }
    $unexpected += @($hostCases | ForEach-Object { "results: unexpected case wreckshop: $_" })
    [void](Assert-AbiRun $copy $unexpected)
}
