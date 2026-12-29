#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../native-rust.ps1"
Invoke-NativeRustSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Role 'server' -Count 40 `
    -MappingSha256 '79DE3F497FE727E345A2777F849418C3EB101F61B6D56CE8C22A16341412C72B'
