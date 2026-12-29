#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    $log = "$copy/tools/stub-guests/movement-odin.log"
    $rows = Get-Content -LiteralPath $log
    Add-Content -LiteralPath $log -Value '16 accepted, 35 refused, 34 recovered'
    [void](Assert-AbiRun $copy 'results: movement-odin did not report 16 accepted, 35 refused, 35 recovered')
    Set-Content -LiteralPath $log -Value $rows[0..1]
    [void](Assert-AbiRun $copy 'results: movement-odin lacks one terminal worker pass after totals')
    Set-Content -LiteralPath $log -Value $rows
    Edit-File "$copy/tools/stub-guests/movement-odin.log" '35 recovered' '34 recovered'
    [void](Assert-AbiRun $copy 'results: movement-odin did not report 16 accepted, 35 refused, 35 recovered')
}
