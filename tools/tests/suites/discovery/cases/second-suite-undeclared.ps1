#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Add-ProbePackage $copy $inventory
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unknown suite probe-v1 in addons/rust/probe/tests/validation.toml'
}
