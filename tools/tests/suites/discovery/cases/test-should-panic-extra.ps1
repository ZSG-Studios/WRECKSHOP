#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Add-ToWorkerBlock $copy 'test tests::boom - should panic ... ok'
    Edit-WorkerBlock $copy "$workers passed;" "$($workers + 1) passed;"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: unexpected case wreckshop_worker: tests::boom')) { throw $run.Output }
}
