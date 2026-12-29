#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    ($inventory.Experiences | Where-Object Id -ceq 'movement').Remove('SuitePending')
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: experience movement needs exactly one of Suite or SuitePending'
}
