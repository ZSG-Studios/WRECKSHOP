#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Add-ExtraMember $copy
    $inventory.Members = @($inventory.Members) + @{ Path = 'game/extra'; Name = 'extra'; State = 'current' }
    Assert-Findings (Compare-Inventory $copy $inventory) @()
}
