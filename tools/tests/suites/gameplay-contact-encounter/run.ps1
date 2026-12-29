#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyRows)
$ErrorActionPreference='Stop'
if ($Inputs.Count) { throw 'gameplay-contact-encounter takes no external inputs.' }
. "$PSScriptRoot/../../suite-runner.ps1"
. "$PSScriptRoot/../../multiplayer/contact-denial/encounter-cases.ps1"
. "$PSScriptRoot/../gameplay-contact-denial/dispatch.ps1"
Invoke-ContactSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -ExpectedCount 43 -LegacyRows:$LegacyRows
