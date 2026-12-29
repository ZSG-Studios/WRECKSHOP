#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if ($run.Exit -or $run.Receipt.result -cne 'pass') { throw "catalog not run: $(Format-Run $run)" }
}
