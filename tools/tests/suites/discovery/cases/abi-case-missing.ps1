#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Edit-File "$copy/tools/stub-guests/movement-c.log" ' R3 ' ' '
    [void](Assert-AbiRun $copy 'results: missing case movement-c: R3')
}
