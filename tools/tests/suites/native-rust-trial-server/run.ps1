#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../native-rust.ps1"
Invoke-NativeRustSuite -SuiteRoot $PSScriptRoot -CaseId $CaseId -Inputs $Inputs -Role 'trial-server' -Count 8 `
    -MappingSha256 'E4A97A2FF2B8F71301376F94DDD48DC0E33CC2EE184EC75929639CD0B926C486'
