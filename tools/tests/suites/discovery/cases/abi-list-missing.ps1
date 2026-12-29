#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Set-Content -LiteralPath "$copy/tools/stub-guests/movement-cpp.log" -Value '16 accepted, 35 refused, 35 recovered'
    [void](Assert-AbiRun $copy 'results: movement-cpp printed 0 case lists')
}
