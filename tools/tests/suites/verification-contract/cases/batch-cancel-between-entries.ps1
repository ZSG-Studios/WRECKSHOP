#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('alpha/second', 'beta', 'alpha/first'))
$visits = Join-Path $CaseRoot 'visits.txt'
$arguments.alpha.VisitFile = $visits
$arguments.beta.VisitFile = $visits
$arguments.alpha.CancelPath = Join-Path $recordRoot 'CANCEL'
Assert-ContractRefusal {
    Invoke-VerificationBatch $plans 'Batch' $arguments
} -Reasons 'Verification cancelled before beta.'
$final = Read-BatchRecord
if ($final.result -cne 'cancelled' -or ($final.selections.result -join ',') -cne 'pass,unstarted,unstarted' -or
    ($final.selections[0].completed -join ',') -cne 'second' -or !$final.selections[0].finishedUtc -or
    ((Get-Content -LiteralPath $visits) -join ',') -cne 'alpha') {
    throw 'Cancellation must retain the first verdict and prevent further dispatch.'
}
foreach ($untouched in $final.selections[1,2]) {
    if ($untouched.startedUtc -or $untouched.finishedUtc -or $untouched.completed.Count -or
        $untouched.observed.Count -or $untouched.scratch) {
        throw 'Cancelled selections must remain unstarted.'
    }
}
