#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

$plan = Resolve-SuiteSelection $available @('alpha/first')
$baseline = Invoke-VerificationCoordinator $plan $arguments.alpha
Assert-SuiteResult $plan $baseline
$arguments.alpha.Nonzero = $true
$prior = Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
$priorValue = $prior.Value
try {
    # The script emits a valid passing verdict before exiting unsuccessfully.
    Assert-ContractRefusal {
        Invoke-VerificationCoordinator $plan $arguments.alpha
    } -Reasons 'Coordinator exited unsuccessfully.'
} finally {
    if ($prior) { $global:LASTEXITCODE = $priorValue }
    else { Remove-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue }
}
