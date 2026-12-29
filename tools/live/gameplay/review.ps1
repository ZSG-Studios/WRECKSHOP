#Requires -Version 7.2
param(
    [Parameter(Mandatory)][ValidateSet('draft','extract','compare')][string]$Phase,
    [Parameter(Mandatory)][string]$ReviewInput,
    [Parameter(Mandatory)][string]$ReviewInputSha256
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/readers.ps1"
. "$PSScriptRoot/closed-pair.ps1"
Invoke-ClosedPairReview $Phase $ReviewInput $ReviewInputSha256
