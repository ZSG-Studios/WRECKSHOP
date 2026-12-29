#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../gameplay-common.ps1"
$report = Invoke-GameplayCases -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Report -ExpectedCount 16
Assert-GameplayOrder $report.Suite $report.Cases.Id $report.Cases.Value
$report
