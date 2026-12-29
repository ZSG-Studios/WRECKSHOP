#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Set-Content -LiteralPath "$copy/$rust/tests/more.toml" -Value 'suite = "nope"'
    Assert-Findings (Compare-Inventory $copy $inventory) "inventory: unexpected file $rust/tests/more.toml"
}
