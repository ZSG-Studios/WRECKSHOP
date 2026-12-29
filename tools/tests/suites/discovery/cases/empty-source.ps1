#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Set-Content -LiteralPath "$copy/$rust/shared/src/bridge.rs" -Value '' -NoNewline
    Assert-Findings (Compare-Inventory $copy $inventory) "inventory: empty input $rust/shared/src/bridge.rs"
}
