#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$dispatch = New-DispatchFixture -CaseRoot $CaseRoot -First "'PASS fabricated'"
$stream = @(Invoke-RegisteredSuite @dispatch -LegacyRows)
Assert-DispatchVisits $dispatch @('first', 'second')
if ($stream.Count -ne 3 -or $stream[0] -cne 'PASS first' -or $stream[1] -cne 'PASS second' -or
    $stream[2].Suite -cne 'alpha' -or $stream[2].Result -cne 'pass' -or
    ($stream[2].Cases.Id -join ',') -cne 'first,second') {
    throw 'Legacy rows must come from completed cases and precede a single structured verdict.'
}
