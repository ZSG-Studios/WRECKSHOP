#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    ($inventory.Experiences | Where-Object Id -ceq 'blank').State = 'pending'
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected experience blank at experiences/blank'
}
