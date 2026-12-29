#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-ManifestRefusal -CaseRoot $CaseRoot -From 'cases/first.ps1' -To '../beta/cases/first.ps1' -Reason 'alpha/first has an invalid source segment '
