#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Add-Content -LiteralPath "$copy/$rust/addon.toml" -Value 'extra = 1'
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        "inventory: unreadable line in $rust/addon.toml: extra = 1"
        "inventory: missing package movement-rust at $rust")
}
