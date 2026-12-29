#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    $before = Get-Snapshot $copy
    Add-Content -LiteralPath "$copy/$rust/shared/src/addon.rs" -Value '// changed'
    Assert-Findings (Get-States $copy $before) @(
        'addons/c/movement: current'
        "${rust}: stale: $rust/shared/src/addon.rs"
        'experiences: current')
}
