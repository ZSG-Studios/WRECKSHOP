#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

Assert-ContractRefusal {
    & "$PSScriptRoot/../run.ps1" -CaseId 'select-ordered-batch' -Inputs @{ Count = 0 }
} -Reasons 'verification-contract takes no external inputs.'
