#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-ManifestRefusal -CaseRoot $CaseRoot -From 'cases/second.ps1' -To 'cases/first.ps1' -Reason 'Repeated source '
