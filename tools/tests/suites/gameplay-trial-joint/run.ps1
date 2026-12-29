#Requires -Version 7.2
param([ValidateNotNullOrEmpty()][string]$CaseId, [hashtable]$Inputs=@{})
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../gameplay-common.ps1"
$gameplay = Join-Path $PSScriptRoot '../../../live/gameplay'
. "$gameplay/readers.ps1"
$fixturePath=Join-Path $PSScriptRoot "../gameplay-trial-occurrences/fixture.ps1"
Assert-EV47CodePin $fixturePath '624DB9795BC6CADEF4C7E9577A799C1742C93470A61BCC67968AA3C4A74BC685'
. $fixturePath
function Invoke-RP46Joint($fixture){
    $fixture.Witness=Read-SH29Witness ($fixture+@{Leg=$fixture.Projection.Leg})
    if ($fixture.Witness.Unavailable) { return @{Status="unavailable"} }
    Assert-LiveTrialOccurrenceClosure @fixture
}
Invoke-GameplayCases -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -ExpectedCount 32 -Report
