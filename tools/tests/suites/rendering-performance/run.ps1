#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string]$CaseId, [hashtable]$Inputs = @{})
$ErrorActionPreference = 'Stop'
$definition = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/suite.psd1"
if ($Inputs.psbase.Count) { throw 'rendering-performance takes no external inputs.' }
if ($definition.Name -cne 'rendering-performance' -or $definition.Coordinator -cne 'run.ps1' -or
    $definition.Cases -isnot [array] -or $definition.Cases.Count -ne 18) {
    throw "Expected the 18 rendering-performance cases in $PSScriptRoot/suite.psd1."
}
$known = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$selected = @(foreach ($entry in $definition.Cases) {
    if ($entry.Id -isnot [string] -or $entry.Id -cnotmatch '\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z' -or
        !$known.Add($entry.Id) -or $entry.File -isnot [string] -or $entry.File -cne "cases/$($entry.Id).ps1") {
        throw "Invalid or repeated rendering-performance case '$($entry.Id)' in $PSScriptRoot/suite.psd1."
    }
    if (!$CaseId -or $entry.Id -ceq $CaseId) { $entry }
})
if (!$selected.Count) { throw "Unknown rendering-performance case '$CaseId' in $PSScriptRoot/suite.psd1." }
$scope = if ($CaseId) { 'case' } else { 'suite' }

. "$PSScriptRoot/../../../live/performance.ps1"
. "$PSScriptRoot/fixtures.ps1"

# Keep the synthetic captures in memory. Each invocation owns its source strings,
# and each case gets fresh lists and a fresh manifest even during a full run.
$source = @{
    server = New-PerformanceFixture 1 authority
    A = New-PerformanceFixture 2 client
    B = New-PerformanceFixture 3 client
}
$fixtureCache = @{}
$completed = foreach ($entry in $selected) {
    $path = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $entry.File))
    try {
        $captures = @{}
        foreach ($name in $source.Keys) {
            $captures[$name] = [Collections.Generic.List[string]]::new($source[$name])
        }
        $reports = @(& $path -Manifest (New-PerformanceManifest) -Captures $captures -Cache $fixtureCache)
        if ($reports.Count -ne 1 -or !$reports[0].headlessServer -or !$reports[0].normalClient) {
            throw 'Expected one checked PF1 report.'
        }
        [pscustomobject]@{ Id = $entry.Id; File = $path; Result = 'pass' }
    } catch {
        throw "rendering-performance/$($entry.Id) ($path) failed. $($_.Exception.Message)"
    }
}
[pscustomobject]@{ Suite = $definition.Name; Scope = $scope; Result = 'pass'; Cases = @($completed) }
