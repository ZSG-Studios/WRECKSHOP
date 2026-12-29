#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Cases.Count -ne 19) { throw "Unexpected launch-pins case count in $PSScriptRoot/suite.psd1" }
if ($Inputs.Count) { throw 'launch-pins uses only its frozen fixtures.' }
$focused = $PSBoundParameters.ContainsKey('CaseId')
$selected = @($suite.Cases | Where-Object { !$focused -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "Unknown launch-pins/$CaseId in $PSScriptRoot/suite.psd1" }
$workspace = [IO.Path]::GetFullPath("$PSScriptRoot/../../../..")
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    . "$PSScriptRoot/../../multiplayer/fixture-slot.ps1"
    $runRoot = Get-FixtureScratch 'test-live-fixtures' 'pins'
} else {
    $runRoot = Join-Path $workspace ".data/testing/live-pins-cases/$([Guid]::NewGuid().ToString('N'))"
}
[void](New-Item -ItemType Directory -Path $runRoot -ErrorAction Stop)
$ordinal = 0
$rows = foreach ($entry in $selected) {
    try {
        # Short subdirectories keep the longest staged Windows paths bounded.
        $caseRoot = Join-Path $runRoot ('c{0:D2}' -f (++$ordinal))
        [void](New-Item -ItemType Directory -Path $caseRoot -ErrorAction Stop)
        $diagnostics = & $entry.File -Inputs $Inputs -CaseRoot $caseRoot
        if (!$?) { throw 'Pin case exited unsuccessfully.' }
        if ($null -ne $diagnostics) { $diagnostics | Out-Host }
    } catch {
        throw "launch-pins/$($entry.Id) [$($entry.File)] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
    }
    [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = @($rows)
    RunDirectory = $runRoot
}
