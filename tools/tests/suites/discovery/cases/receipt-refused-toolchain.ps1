#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    # Asking a program for its version starts it, so a refused toolchain must not be asked.
    Add-Content -LiteralPath "$copy/tools/windows/toolchain.ps1" -Value "function Assert-RecordedCompiler { throw 'toolchain refused' }"
    Add-Content -LiteralPath "$copy/tools/runs.ps1" -Value "function Get-ToolVersion { [IO.File]::WriteAllText('$copy/started', ''); 'stub 1.0' }"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.error -cne 'toolchain refused' -or
        (Test-Path -LiteralPath "$copy/started")) { throw (Format-Run $run) }
}
