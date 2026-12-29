#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Add-ToWorkerBlock $copy 'test tests::sneaky ... ignored'
    $null = Invoke-Launcher $copy '' 'test'
    $now = (Invoke-Launcher $copy '' 'stale').Output.Trim()
    if ($now -cnotmatch '^workspace/test/\S+ current, receipt result fail$') { throw "failure hidden: $now" }
}
