#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    Add-Content -LiteralPath "$copy/$rust/tests/validation.toml" -Value 'cases = ["skip-me"]'
    Assert-Findings (Compare-Inventory $copy $inventory) "inventory: mismatch $rust/tests/validation.toml: cases"
}
