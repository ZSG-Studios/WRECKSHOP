#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('alpha/second','beta','alpha/first'))
Invoke-VerificationBatch $plans 'Batch' $arguments
$final = Read-BatchRecord
if ($final.result -cne 'pass' -or ($final.selections.scope -join ',') -cne 'case,suite,case' -or
    ($final.selections[0].completed -join ',') -cne 'second' -or
    ($final.selections[1].completed -join ',') -cne 'first,second' -or
    ($final.selections[2].completed -join ',') -cne 'first') {
    throw 'Even every case in a batch must retain its original focus and order.'
}
