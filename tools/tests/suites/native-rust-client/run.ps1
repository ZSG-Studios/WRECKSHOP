#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../native-rust.ps1"
Invoke-NativeRustSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Role 'client' -Count 33 `
    -MappingSha256 'E3CC2D213886A1C4CB5074B00B026730B9B0882A7728C251020711A0EE818F49'
