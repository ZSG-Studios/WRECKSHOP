#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    Edit-File "$copy/tools/tests/expected.psd1" "'E4', 'K1')" "'E4')"
    New-AbiLauncher $copy
    [void](Assert-AbiRun $copy 'results: unexpected case K1')
}
