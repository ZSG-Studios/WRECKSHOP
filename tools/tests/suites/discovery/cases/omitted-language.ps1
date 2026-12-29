#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Remove-Item -LiteralPath "$copy/addons/zig/movement" -Recurse
    $withoutZig = @($inventory.Packages | Where-Object Id -cne 'movement-zig')
    Assert-Findings (Compare-MovementSelection $withoutZig @()) 'inventory: expected one current movement package for zig'
    Assert-Findings (Compare-MovementSelection $withoutZig @('rust','zig')) 'inventory: expected one current movement package for zig'
    Assert-Findings (Compare-MovementSelection $withoutZig @('rust')) @()
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: missing package movement-zig at addons/zig/movement'
}
