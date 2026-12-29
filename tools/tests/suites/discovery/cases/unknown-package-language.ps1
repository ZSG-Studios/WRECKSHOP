#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    ($inventory.Packages | Where-Object Id -ceq 'movement-zig').Language = 'zog'
    Edit-File "$copy/addons/zig/movement/addon.toml" 'language = "zig"' 'language = "zog"'
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unknown language zog for package movement-zig'
}
