#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../native-rust.ps1"
Invoke-NativeRustSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Role 'worker-trace' -Count 5 `
    -MappingSha256 'D2E207EB08332C300379D8C93A12676E6626B5C6F1723DAA75B423CBF294DC21'
