#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Edit-File "$copy/tools/stub-guests/movement-luau.log" ' R35' ' R35 R36'
    [void](Assert-AbiRun $copy 'results: unexpected case movement-luau: R36')
}
