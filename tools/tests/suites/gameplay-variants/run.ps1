#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../gameplay-common.ps1"
Invoke-GameplayCases -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Report -ExpectedCount 19
