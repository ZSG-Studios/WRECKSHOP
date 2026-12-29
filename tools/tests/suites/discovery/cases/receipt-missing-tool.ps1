#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Add-Content -LiteralPath "$copy/tools/runs.ps1" -Value "function Get-ToolVersion { 'missing: stub has no tool' }"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or !"$($run.Receipt.error)".Contains('build.compiler') -or
        $run.Receipt.build.compiler -ne 'missing: stub has no tool') { throw $run.Output }
}
