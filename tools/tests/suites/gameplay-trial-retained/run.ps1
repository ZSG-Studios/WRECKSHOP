#Requires -Version 7.2
param([ValidateNotNullOrEmpty()][string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../gameplay-common.ps1"
$gameplay = Join-Path $PSScriptRoot '../../../live/gameplay'
. "$gameplay/readers.ps1"
. "$PSScriptRoot/fixture.ps1"
Invoke-GameplayCases -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -ExpectedCount 26 -Report
