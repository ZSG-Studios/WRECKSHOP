#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Copy-Item -LiteralPath "$copy/$rust" -Destination "$copy/addons/rust/second" -Recurse
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        'inventory: unexpected package movement-rust at addons/rust/second'
        'inventory: duplicate package movement-rust')
}
