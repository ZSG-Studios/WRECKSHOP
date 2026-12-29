#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('alpha/first','beta'))
$arguments.alpha.Change = $true
Assert-ContractRefusal { Invoke-VerificationBatch $plans 'Batch' $arguments } -Reasons "alpha/first [$($plans[0].Cases[0].File)] Registered inputs changed while running."
$final = Read-BatchRecord
if ($final.result -cne 'fail' -or $final.selections[0].completed.Count -or $final.selections[1].result -cne 'unstarted') {
    throw 'A changed case must invalidate the batch.'
}
