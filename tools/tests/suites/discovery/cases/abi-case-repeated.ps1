#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Edit-File "$copy/tools/stub-guests/movement-zig.log" ' V8 ' ' V8 V8 '
    [void](Assert-AbiRun $copy 'results: duplicate case movement-zig: V8')
}
