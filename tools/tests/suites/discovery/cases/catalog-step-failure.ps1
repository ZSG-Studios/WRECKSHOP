#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Set-Content -LiteralPath "$copy/tools/stub-catalog-throws" -Value 'x'
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or $run.Receipt.result -ne 'fail' -or !"$($run.Receipt.error)".Contains('catalog cannot start')) {
        throw "no failed receipt: $($run.Output)"
    }
}
