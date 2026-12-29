#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Rename-Item -LiteralPath "$copy/$rust" -NewName 'walk'
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        'inventory: unexpected package movement-rust at addons/rust/walk'
        'inventory: missing package movement-rust at addons/rust/movement')
}
