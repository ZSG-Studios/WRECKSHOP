#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('alpha/second', 'beta', 'alpha/first'))
$arguments.beta.Fail = $true
Assert-ContractRefusal { Invoke-VerificationBatch $plans 'Batch' $arguments } -Reasons "beta [$($plans[1].Coordinator)] Synthetic coordinator refusal."
$final = Read-BatchRecord
if ($final.result -cne 'fail' -or ($final.selections.result -join ',') -cne 'pass,fail,unstarted' -or
    ($final.selections[0].completed -join ',') -cne 'second' -or $final.selections[1].completed.Count -or
    $final.selections[2].startedUtc -or $final.selections[2].completed.Count) {
    throw 'A stopped batch must distinguish the failed selection from unstarted cases.'
}
