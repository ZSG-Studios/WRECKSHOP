#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Add-ExtraMember $copy
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected member game/extra'
}
