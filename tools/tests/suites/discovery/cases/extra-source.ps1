#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Set-Content -LiteralPath "$copy/$rust/shared/src/extra.rs" -Value '// extra'
    Assert-Findings (Compare-Inventory $copy $inventory) "inventory: unexpected file $rust/shared/src/extra.rs"
}
