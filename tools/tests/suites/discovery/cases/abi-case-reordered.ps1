#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Edit-File "$copy/tools/stub-guests/movement-csharp.log" ' R4 R5 ' ' R5 R4 '
    [void](Assert-AbiRun $copy 'results: movement-csharp ran R5 where R4 belongs')
}
