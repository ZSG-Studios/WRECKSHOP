#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    $record = $inventory.Experiences | Where-Object Id -ceq 'movement'
    $record.Suite = 'movement-live'
    [void][IO.Directory]::CreateDirectory("$copy/experiences/movement/tests")
    Set-Content -LiteralPath "$copy/experiences/movement/tests/validation.toml" -Value 'suite = "movement-live"'
    Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: experience movement needs exactly one of Suite or SuitePending'
}
