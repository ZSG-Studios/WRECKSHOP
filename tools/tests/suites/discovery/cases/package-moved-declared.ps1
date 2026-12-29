#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Rename-Item -LiteralPath "$copy/$rust" -NewName 'walk'
    ($inventory.Packages | Where-Object Id -ceq 'movement-rust').Path = 'addons/rust/walk'
    Assert-Findings (Compare-Inventory $copy $inventory) @()
}
