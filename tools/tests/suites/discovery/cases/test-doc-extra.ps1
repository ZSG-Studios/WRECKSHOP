#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Add-Content -LiteralPath "$copy/tools/stub-test.txt" -Value @(
        '   Doc-tests wreckshop_world', 'running 1 test', 'test game/shared/world/src/lib.rs - f (line 3) ... ok'
        'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out')
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: unexpected case doc:wreckshop_world: game/shared/world/src/lib.rs - f (line 3)')) { throw $run.Output }
}
