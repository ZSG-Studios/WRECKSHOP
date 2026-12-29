#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('alpha/first', 'beta'))
$visits = Join-Path $CaseRoot 'visits.txt'
$arguments.alpha.VisitFile = $visits
$arguments.beta.VisitFile = $visits
$createRecord = ${function:New-VerificationRun}
function New-VerificationRun([string] $Area) {
    $directory = & $createRecord $Area
    Set-Content -LiteralPath (Join-Path $directory 'CANCEL') -Value 'Cancel before first entry'
    $directory
}
Assert-ContractRefusal {
    Invoke-VerificationBatch $plans 'Batch' $arguments
} -Reasons 'Verification cancelled before alpha/first.'
$final = Read-BatchRecord
if ($final.result -cne 'cancelled' -or ($final.selections.result -join ',') -cne 'unstarted,unstarted' -or
    (Test-Path -LiteralPath $visits)) {
    throw 'A pending cancellation must stop before the first coordinator.'
}
foreach ($untouched in $final.selections) {
    if ($untouched.startedUtc -or $untouched.finishedUtc -or $untouched.completed.Count -or
        $untouched.observed.Count -or $untouched.scratch) {
        throw 'Pre-cancelled selections must have no execution evidence.'
    }
}
