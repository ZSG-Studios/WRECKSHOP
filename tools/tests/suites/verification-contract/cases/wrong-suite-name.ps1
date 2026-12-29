#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-ManifestRefusal -CaseRoot $CaseRoot -From "Name = 'alpha'" -To "Name = 'renamed'" -Reason 'Invalid suite declaration in '
