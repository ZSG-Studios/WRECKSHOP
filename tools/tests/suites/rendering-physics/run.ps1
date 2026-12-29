#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Name -cne 'rendering-physics' -or $suite.Cases.Count -ne 68) {
    throw 'rendering-physics suite.psd1 has an unexpected case inventory'
}
$selected = @($suite.Cases | Where-Object { !$CaseId -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "rendering-physics suite.psd1 has no case '$CaseId'" }
$results = [Collections.Generic.List[object]]::new()
if ($Inputs.psbase.Count) { throw 'rendering-physics takes no external inputs.' }
. "$PSScriptRoot/../../../live/performance.ps1"
. "$PSScriptRoot/../../../live/h11-functional.ps1"
$fixturePath = Join-Path $PSScriptRoot 'fixtures.ps1'
foreach ($spec in $selected) {
    try {
        # Each child scope gets a fresh in-memory fixture. No filesystem output is shared.
        $observed = @(& {
            . $fixturePath
            & $spec.File
        })
        if ($observed.Count -ne 1 -or $observed[0] -isnot [string] -or $observed[0] -cnotmatch '^PASS .+') {
            throw 'Expected exactly one passing assertion'
        }
        $results.Add([pscustomobject]@{ Id=$spec.Id; File=$spec.File; Result='pass'; Label=$observed[0] })
    } catch {
        throw ("rendering-physics/" + $spec.Id + " [$($spec.File)] " + $_.Exception.Message)
    }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = $(if ($CaseId) { 'case' } else { 'suite' })
    Result = 'pass'
    Cases = $results.ToArray()
}
