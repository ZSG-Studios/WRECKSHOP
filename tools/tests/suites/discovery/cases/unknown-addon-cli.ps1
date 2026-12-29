#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    # In a copy, so another run in this checkout cannot add or retire a folder.
    New-Launcher $copy
    $run = Invoke-Launcher $copy '' 'check-addon', 'movement-nope'
    if (!$run.Exit -or $run.Output -cnotmatch 'unknown addon movement-nope') { throw "not refused: $($run.Output)" }
    if (Test-Path -LiteralPath "$copy/.data/validation") { throw 'A refused addon created a run.' }
}
