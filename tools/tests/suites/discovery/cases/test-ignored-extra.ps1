#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Add-ToWorkerBlock $copy 'test tests::sneaky ... ignored'
    Edit-WorkerBlock $copy "$workers passed; 0 failed; 0 ignored" "$workers passed; 0 failed; 1 ignored"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: ignored case wreckshop_worker: tests::sneaky') -or
        $run.Receipt.skipped[0].reason -ne 'missing: Cargo printed no reason') { throw "passed or unexplained: $(Format-Run $run)" }
}
