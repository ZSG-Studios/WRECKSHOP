#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    ($inventory.Suites | Where-Object Id -ceq 'movement-abi-v2').Cases = 'shared-worker-fixture', 'shared-worker-fixture'
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: duplicate case movement-abi-v2/shared-worker-fixture'
}
