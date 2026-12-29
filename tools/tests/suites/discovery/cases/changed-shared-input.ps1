#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    $before = Get-Snapshot $copy
    Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value '// changed'
    Assert-Findings (Get-States $copy $before) @(
        'addons/c/movement: stale: sdk/abi/abi.h'
        "${rust}: current"
        'experiences: current')
}
