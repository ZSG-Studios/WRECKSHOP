#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
if ($null -eq $Inputs -or $Inputs.psbase.Count) { throw 'build-run-history takes no external inputs.' }

. "$PSScriptRoot/../build-selection.ps1"
$expected = 'labeled-collisions','retain-two-completions','default-retention','subject-eligibility',
    'list-isolation','stale-claims','terminal-receipts','missing-start-signal','concurrent-claims'
$suite = Read-BuildSuite $PSScriptRoot $expected
$progress = Get-BuildProgress $suite.Root $CaseId
$selected = @($suite.Cases)
if ($CaseId) {
    $selected = @($selected | Where-Object Id -ceq $CaseId)
    if ($selected.Count -ne 1) { throw "build-run-history unknown or duplicate case '$CaseId' in $PSScriptRoot/suite.psd1" }
}
if (!$selected.Count) { throw "build-run-history has no cases in $PSScriptRoot/suite.psd1" }
$tools = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$workspace = Split-Path -Parent $tools
. (Join-Path $tools 'runs.ps1')
. (Join-Path $tools 'retention.ps1')
. (Join-Path $PSScriptRoot 'fixtures.ps1')

$results = foreach ($entry in $selected) {
    $file = $entry.File
    try {
        Invoke-HistoryFixture $file | Out-Host
        if ($progress) { $progress.Observed.Add($entry.Id) }
        [pscustomobject]@{ Id = $entry.Id; File = $file; Result = 'pass' }
    } catch {
        throw "$($suite.Name)/$($entry.Id) [$file] $($_.Exception.Message)"
    }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = @($results)
}
