#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/game/Cargo.toml" "[package]`nname = `"wreckshop`"" "[package]`nname = `"renamed`""
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: mismatch game/Cargo.toml: name'
}
