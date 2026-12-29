#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plan = Resolve-SuiteSelection $available @('alpha/first')
$baseline = Invoke-VerificationCoordinator $plan $arguments.alpha
Assert-SuiteResult $plan $baseline
$arguments.alpha.Duplicate = $true
Assert-ContractRefusal {
    Invoke-VerificationCoordinator $plan $arguments.alpha
} -Reasons 'alpha requires one passing case result'
