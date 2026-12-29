#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plans = @(Resolve-SuiteSelection $available @('beta', 'alpha/first'))
Assert-VerificationInputs $plans $arguments
foreach ($map in @(@{ alpha = 'path' }, @{ Alpha = @{} }, @{ unused = @{} })) {
    Assert-ContractRefusal { Invoke-VerificationBatch $plans 'Batch' $map } -Reasons 'Every input must name'
}
if (Test-Path -LiteralPath $recordRoot) { throw 'Rejected inputs must stop before dispatch.' }
