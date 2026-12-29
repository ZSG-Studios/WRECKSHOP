#Requires -Version 7.2
[CmdletBinding(DefaultParameterSetName='Suite')]
param(
    [Parameter(ParameterSetName='Suite')][ValidateNotNullOrEmpty()][string]$CaseId,
    [hashtable]$Inputs = @{},
    [Parameter(Mandatory,ParameterSetName='Compatibility')][switch]$LegacyReadiness
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Name -cne 'rendering-display' -or $suite.Cases.Count -ne 28) {
    throw "Expected the 28 rendering-display cases in $PSScriptRoot/suite.psd1"
}
if ($Inputs.psbase.Count) { throw 'rendering-display takes no external inputs.' }
$selected = @(foreach ($entry in $suite.Cases) {
    if ([IO.Path]::GetRelativePath($suite.Root, $entry.File).Replace('\','/') -cne "cases/$($entry.Id).ps1") {
        throw "Unexpected rendering-display/$($entry.Id) file $($entry.File)"
    }
    if ($LegacyReadiness -and $entry.Id -cnotlike 'readiness-*') { continue }
    if (!$CaseId -or $entry.Id -ceq $CaseId) { $entry }
})
if (!$selected.Count) { throw "Unknown rendering-display case '$CaseId' in $PSScriptRoot/suite.psd1" }
if ($LegacyReadiness -and $selected.Count -ne 13) { throw 'Expected the original 13 display readiness cases' }

$results = @(foreach ($entry in $selected) {
    try {
        # A child script scope keeps fake clocks, fixtures and helper functions local.
        $observed = @(& $entry.File -Inputs ($Inputs.Clone()))
        if ($observed.Count -ne 1 -or $observed[0] -isnot [string] -or $observed[0] -cnotmatch '\APASS:? .+\z') {
            throw 'Expected one named PASS result'
        }
        [pscustomobject]@{Id=$entry.Id; File=$entry.File; Result='pass'; Label=$observed[0]}
    } catch {
        throw "rendering-display/$($entry.Id) [$($entry.File)] $($_.Exception.Message)"
    }
})
[pscustomobject]@{
    Suite=$suite.Name
    Scope=if ($LegacyReadiness) { 'compatibility' } elseif ($CaseId) { 'case' } else { 'suite' }
    Result='pass'
    Cases=$results
}
