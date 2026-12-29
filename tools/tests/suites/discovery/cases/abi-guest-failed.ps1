#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Set-Content -LiteralPath "$copy/tools/stub-guests/movement-rust.log" -Value 'broken', 'Error: R7: the guest accepted it'
    [void](Assert-AbiRun $copy 'results: movement-rust fail: Error: R7: the guest accepted it')
}
