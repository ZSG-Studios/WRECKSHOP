#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    # Every test passes, but Cargo itself does not.
    New-AbiLauncher $copy
    Set-Content -LiteralPath "$copy/tools/stub-test-exit" -Value ''
    [void](Assert-AbiRun $copy 'results: cargo test exited with code 101')
}
