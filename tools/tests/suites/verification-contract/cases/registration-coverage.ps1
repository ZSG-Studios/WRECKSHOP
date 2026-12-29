#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$suite = Read-RegisteredSuite -SuiteRoot (Split-Path -Parent $PSScriptRoot)
$files = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter '*.ps1' -Force)
if ($suite.Cases.Count -ne $files.Count) { throw 'Verification contract cases and registration differ.' }
foreach ($file in $files) {
    $entries = @($suite.Cases | Where-Object { $_.Id -ceq $file.BaseName -and $_.File -ceq $file.FullName })
    if ($entries.Count -ne 1) { throw "Expected one matching entry for $($file.Name)." }
}
