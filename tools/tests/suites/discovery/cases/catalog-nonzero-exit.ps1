#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Set-Content -LiteralPath "$copy/tools/stub-catalog-exit" -Value 'x'
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or "$($run.Receipt.error)" -cne 'results: --catalog exited with code 3') {
        throw "unclear: $($run.Receipt.error)"
    }
}
