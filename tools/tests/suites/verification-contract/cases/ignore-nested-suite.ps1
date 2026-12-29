#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$root = New-ContractRegistry -CaseRoot $CaseRoot
$nested = Join-Path $root 'alpha/nested'
[void][IO.Directory]::CreateDirectory($nested)
Set-Content -LiteralPath "$nested/suite.psd1" -Value "@{ Name = 'incomplete' }"
$suites = @(Get-RegisteredSuites -Root $root)
if ($suites.Count -ne 2 -or (($suites.Name | Sort-Object) -join ',') -cne 'alpha,beta') {
    throw 'Discovery must read only the direct suite directories.'
}
