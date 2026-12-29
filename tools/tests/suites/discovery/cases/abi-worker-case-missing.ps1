#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    # The name is gone from the list too, so only the frozen case ID can show the gap.
    Edit-File "$copy/tools/tests/expected.psd1" "            'check::faults::c6_a_looping_load_ends_on_its_own_budget'`n" ''
    New-AbiLauncher $copy
    $gone = 'test check::faults::c6_a_looping_load_ends_on_its_own_budget ... ok'
    $stub = "$copy/tools/stub-test.txt"
    Set-Content -LiteralPath $stub -Value (@(Get-Content -LiteralPath $stub) -cne $gone)
    Edit-File $stub "running $workers tests" "running $($workers - 1) tests"
    Edit-File $stub "$workers passed;" "$($workers - 1) passed;"
    [void](Assert-AbiRun $copy 'results: missing case C6')
}
