#Requires -Version 7.2
[CmdletBinding()]
param([hashtable] $Inputs, [Parameter(Mandatory)][string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../../suite-runner.ps1"
. "$PSScriptRoot/../fixtures.ps1"

$dispatch = New-DispatchFixture -CaseRoot $CaseRoot -First "throw 'Unexpected sibling'"
$stream = @(Invoke-RegisteredSuite @dispatch -CaseId 'second')
Assert-DispatchVisits $dispatch @('second')
if ($stream.Count -ne 1 -or $stream[0].Suite -cne 'alpha' -or $stream[0].Scope -cne 'case' -or
    $stream[0].Result -cne 'pass' -or $stream[0].Cases.Count -ne 1 -or $stream[0].Cases[0].Id -cne 'second' -or
    $stream[0].Cases[0].Result -cne 'pass' -or
    $stream[0].Cases[0].File -cne [IO.Path]::Combine($dispatch.SuiteRoot, 'cases', 'second.ps1')) {
    throw 'The focused case did not produce its own single result.'
}
