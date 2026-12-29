#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    $before = Get-Snapshot $copy
    Add-Content -LiteralPath "$copy/README.md" -Value 'changed'
    Add-Content -LiteralPath "$copy/sdk/languages/csharp/README.md" -Value 'changed'
    $inventory = Get-Inventory
    $hash = Get-RecordHash $inventory 'movement-rust'
    ($inventory.Packages | Where-Object Id -ceq 'movement-c').Version = '9.9.9'
    if ((Get-RecordHash $inventory 'movement-rust') -cne $hash) { throw 'Another package row changed this record.' }
    ($inventory.Suites | Where-Object Id -ceq 'worker-abi').Cases += 'V17'
    if ((Get-RecordHash $inventory 'movement-rust') -ceq $hash) { throw 'A changed worker wire case kept a guest receipt current.' }
    Assert-Findings (Get-States $copy $before) @(
        'addons/c/movement: current', "${rust}: current", 'experiences: current')
}
