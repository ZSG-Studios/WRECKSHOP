#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Remove-Item -LiteralPath "$copy/$rust/shared/src/bridge.rs"
    Assert-Findings (Compare-Inventory $copy $inventory) "inventory: missing input $rust/shared/src/bridge.rs"
}
