#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy -Foreign
    [void](Assert-AbiRun $copy $foreignFindings)
    # Without the worker's own C6, the three foreign tests must not replace it.
    $gone = 'check::faults::c6_a_looping_load_ends_on_its_own_budget'
    Edit-File "$copy/tools/tests/expected.psd1" "            '$gone'`n" ''
    Edit-WorkerBlock $copy "test $gone ... ok" 'test tests::other ... ok'
    [void](Assert-AbiRun $copy ($foreignFindings + 'results: missing case C6' + 'results: unexpected case wreckshop_worker: tests::other'))
}
