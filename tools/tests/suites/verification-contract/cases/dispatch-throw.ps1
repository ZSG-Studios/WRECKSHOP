#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-DispatchFailure -CaseRoot $CaseRoot -Body "throw 'synthetic refusal'" -Message 'synthetic refusal'
