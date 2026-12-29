#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    $delivery = "$copy/markdowns/plan/delivery.md"
    Assert-Findings (Test-Checks $copy $inventory) @()
    Add-Content -LiteralPath $delivery -Value @('', '## Qualification order', '')
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: expected one qualification section'
}
