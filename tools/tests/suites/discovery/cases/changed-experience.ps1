#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Edit-File "$copy/experiences/movement/experience.toml" '0.1.0' '0.2.0'
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: mismatch experiences/movement/experience.toml: version'
}
