#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$body = '[pscustomobject]@{ Suite = "alpha"; Result = "pass" }'
Assert-DispatchFailure -CaseRoot $CaseRoot -Body $body -Message 'Unexpected case output.'
