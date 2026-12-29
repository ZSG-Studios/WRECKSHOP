#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$evidence = Get-DispatchEvidence $CaseRoot
Assert-ContractRefusal {
    Assert-SuiteResult -Plan $evidence.Plan -Result @($evidence.Verdict, $evidence.Verdict)
} -Reasons 'alpha requires one passing suite result'
