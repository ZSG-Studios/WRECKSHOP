#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    $delivery = "$copy/markdowns/plan/delivery.md"
    Assert-Findings (Test-Checks $copy $inventory) @()
    $row = @(Get-Content -LiteralPath $delivery | Where-Object { $_.StartsWith('| [N0](') })
    if ($row.Count -ne 1) { throw 'Expected one N0 row in the unmodified qualification table.' }
    Edit-File $delivery $row[0] ($row[0] + [Environment]::NewLine + '| [N0](broken) | missing fields |')
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: malformed qualification row'
}
