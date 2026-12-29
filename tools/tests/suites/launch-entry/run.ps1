#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($Inputs.Count) { throw 'launch-entry only uses synthetic fixtures.' }
. "$PSScriptRoot/../../suite-runner.ps1"
$manifest = Read-RegisteredSuite $PSScriptRoot
if ($manifest.Cases.Count -ne 6) { throw "Incomplete launch-entry inventory in $PSScriptRoot/suite.psd1" }
if ($PSBoundParameters.ContainsKey('CaseId') -and !$CaseId) { throw 'Expected a launch-entry case ID.' }
$previousModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
try {
    Invoke-RegisteredSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs
} finally {
    [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process')
}
