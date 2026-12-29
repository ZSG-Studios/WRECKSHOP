#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../native-rust.ps1"
Invoke-NativeRustSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Role 'trial-client' -Count 30 `
    -MappingSha256 'FEDD4B4A0D33726D395F72BC60D107700A141A1BFFC6CC754A1967FBFF688C7E'
