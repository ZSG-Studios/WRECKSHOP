#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/Cargo.toml" '"game/runtime/addon-worker",' ''
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: missing member game/runtime/addon-worker'
}
