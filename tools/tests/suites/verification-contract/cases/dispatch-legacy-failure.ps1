#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$dispatch = New-DispatchFixture -CaseRoot $CaseRoot -First "throw 'synthetic refusal'"
$path = [IO.Path]::Combine($dispatch.SuiteRoot, 'cases', 'first.ps1')
$reason = "alpha/first [$path] synthetic refusal"
$rows = [Collections.Generic.List[object]]::new()
Assert-ContractRefusal {
    Invoke-RegisteredSuite @dispatch -LegacyRows -ContinueOnFailure | ForEach-Object { $rows.Add($_) }
} -Reasons $reason
Assert-DispatchVisits $dispatch @('first', 'second')
if ($rows.Count -ne 2 -or $rows[0] -cne "FAIL first $reason" -or $rows[1] -cne 'PASS second') {
    throw 'The legacy aggregate must retain both rows and withhold the success verdict.'
}
