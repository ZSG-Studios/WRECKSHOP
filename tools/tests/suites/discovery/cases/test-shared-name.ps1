#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    foreach ($binary in 'wreckshop = @(', 'wreckshop_worker = @(') {
        Edit-File "$copy/tools/tests/expected.psd1" $binary "$binary`n            'tests::same'"
    }
    New-Launcher $copy
    Add-ToWorkerBlock $copy 'test tests::same ... ok'
    Edit-WorkerBlock $copy "$workers passed;" "$($workers + 1) passed;"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: missing case wreckshop: tests::same')) { throw $run.Output }
}
