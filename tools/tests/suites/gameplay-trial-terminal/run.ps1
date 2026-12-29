#Requires -Version 7.2
param([ValidateNotNullOrEmpty()][string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../gameplay-common.ps1"
$gameplay = Join-Path $PSScriptRoot '../../../live/gameplay'
. "$gameplay/readers.ps1"
$fixturePath=Join-Path $PSScriptRoot "../gameplay-trial-occurrences/fixture.ps1"
Assert-EV47CodePin $fixturePath '624DB9795BC6CADEF4C7E9577A799C1742C93470A61BCC67968AA3C4A74BC685'
. $fixturePath
. "$PSScriptRoot/fixture.ps1"
Invoke-GameplayCases -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -ExpectedCount 15 -Report
