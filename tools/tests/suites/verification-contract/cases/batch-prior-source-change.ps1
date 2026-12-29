#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('alpha/first','beta'))
$arguments.beta.ChangePrior = $true
Assert-ContractRefusal { Invoke-VerificationBatch $plans 'Batch' $arguments } -Reasons 'Registered inputs changed after alpha'
$final = Read-BatchRecord
if ($final.result -cne 'fail' -or ($final.selections.result -join ',') -cne 'pass,pass') {
    throw 'Batch validation must invalidate changed earlier inputs without replacing the original selection records.'
}
