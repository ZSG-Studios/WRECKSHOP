#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    $inventory.Packages = @($inventory.Packages) + ($inventory.Packages | Where-Object Id -ceq 'movement-zig')
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        'inventory: duplicate record package ID movement-zig'
        'inventory: duplicate record package path addons/zig/movement')
}
