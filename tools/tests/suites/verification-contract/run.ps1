#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.PSBase.Count) { throw 'verification-contract takes no external inputs.' }
. "$PSScriptRoot/../../suite-runner.ps1"
$frozen = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/../../expected.psd1"
$expected = @($frozen.Suites | Where-Object Id -ceq 'verification-contract')
$registered = Read-RegisteredSuite $PSScriptRoot
if ($expected.Count -ne 1 -or $expected[0].State -cne 'current' -or
    ($expected[0].Cases -join ',') -cne ($registered.Cases.Id -join ',')) {
    throw 'Verification controls differ from expected.psd1.'
}
Invoke-RegisteredSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs
