#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyRows)
$ErrorActionPreference = 'Stop'
if ($Inputs.Count) { throw 'launch-trial-routing accepts only its fixed fixtures.' }
if ($PSBoundParameters.ContainsKey('CaseId') -and !$CaseId) {
    throw "Invalid launch-trial-routing/$CaseId in $PSScriptRoot/suite.psd1"
}
. "$PSScriptRoot/../../suite-runner.ps1"

$inventory = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/../../expected.psd1"
$expected = @($inventory.Suites | Where-Object Id -ceq 'live-trial-routing-fixture')
$declared = Read-RegisteredSuite $PSScriptRoot
if ($expected.Count -ne 1 -or $expected[0].State -cne 'current' -or $expected[0].Runner -cne 'script' -or
    $declared.Cases.Count -ne 14 -or ($expected[0].Cases -join '|') -cne ($declared.Cases.Id -join '|')) {
    throw "Trial routing fixture selection differs from the registered cases in $PSScriptRoot/suite.psd1."
}
$previousModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    Invoke-RegisteredSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -LegacyRows:$LegacyRows
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process')
}
