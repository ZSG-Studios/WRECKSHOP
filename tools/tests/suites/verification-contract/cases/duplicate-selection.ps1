#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-SelectionRefusal -CaseRoot $CaseRoot -Selectors @('beta/first', 'alpha', 'beta/first') -Reason 'Overlapping selection at beta/first.'
