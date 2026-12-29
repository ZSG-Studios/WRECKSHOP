#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/$rust/tests/validation.toml" 'movement-abi-v2' 'nope'
    Assert-Findings (Compare-Inventory $copy $inventory) "inventory: unknown suite nope in $rust/tests/validation.toml"
}
