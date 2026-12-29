#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Add-ProbePackage $copy $inventory
    $inventory.Suites = @($inventory.Suites) + @{ Id = 'probe-v1'; State = 'current'; Runner = 'worker'; Cases = @('probe') }
    Assert-Findings (Compare-Inventory $copy $inventory) @()
    Assert-MovementWorkerSuite ($inventory.Suites | Where-Object Id -ceq 'movement-abi-v2')
    try { Assert-MovementWorkerSuite ($inventory.Suites | Where-Object Id -ceq 'probe-v1') }
    catch { if ($_.Exception.Message -ceq 'No matching movement v2 worker fixture for the declared suite.') { return }; throw }
    throw 'Discovery of a new suite cannot authorize the movement worker to credit it.'
}
