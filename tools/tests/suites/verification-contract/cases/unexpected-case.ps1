#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-ResultRefusal -CaseRoot $CaseRoot -Change {
    param($verdict)
    $verdict.Cases += [pscustomobject]@{ Id = 'third'; File = $verdict.Cases[0].File; Result = 'pass' }
}
