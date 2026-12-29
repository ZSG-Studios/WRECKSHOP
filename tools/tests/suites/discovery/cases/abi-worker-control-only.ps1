#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    # K1's own test is gone from the list too, and only its control is left.
    $gone = 'check::checkpoint::k1_a_peer_and_a_replacement_continue_after_another_guest_fails'
    Edit-File "$copy/tools/tests/expected.psd1" "            '$gone'`n" ''
    New-AbiLauncher $copy
    $stub = "$copy/tools/stub-test.txt"
    Set-Content -LiteralPath $stub -Value (@(Get-Content -LiteralPath $stub) -cne "test $gone ... ok")
    Edit-File $stub "running $workers tests" "running $($workers - 1) tests"
    Edit-File $stub "$workers passed;" "$($workers - 1) passed;"
    [void](Assert-AbiRun $copy 'results: missing case K1')
}
