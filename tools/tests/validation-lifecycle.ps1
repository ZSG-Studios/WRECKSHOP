#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/suites/build-validation-lifecycle/dispatch.ps1" @PSBoundParameters |
    ForEach-Object { $_.Message }
