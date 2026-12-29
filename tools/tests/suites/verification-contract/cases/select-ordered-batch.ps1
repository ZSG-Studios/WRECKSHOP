#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$root = New-ContractRegistry -CaseRoot $CaseRoot
$suites = @(Get-RegisteredSuites -Root $root)
$plans = @(Resolve-SuiteSelection -Suites $suites -Selectors @('beta/second', 'alpha'))
if ($plans.Count -ne 2 -or $plans[0].Name -cne 'beta' -or $plans[0].CaseId -cne 'second' -or
    $plans[0].Cases.Count -ne 1 -or $plans[0].Cases[0].Id -cne 'second' -or
    $plans[0].Cases[0].File -cne [IO.Path]::Combine($root, 'beta', 'cases', 'second.ps1') -or
    $plans[1].Name -cne 'alpha' -or $plans[1].CaseId -or $plans[1].Cases.Count -ne 2 -or
    ($plans[1].Cases.Id -join ',') -cne 'first,second' -or
    $plans[1].Coordinator -cne [IO.Path]::Combine($root, 'alpha', 'run.ps1')) {
    throw 'A batch must preserve selector order, case scope and the exact registered files.'
}
