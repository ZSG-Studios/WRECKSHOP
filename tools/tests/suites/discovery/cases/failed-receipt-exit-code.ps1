#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    "function Get-ToolVersion { 'missing: control' }" | Add-Content -LiteralPath "$copy/tools/runs.ps1"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.exitCode -ne 1 -or
        !"$($run.Receipt.error)".StartsWith('Receipt lacks a required field: build.compiler')) {
        throw "a failed receipt recorded success: $(Format-Run $run)"
    }
}
