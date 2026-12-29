#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyRows)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Cases.Count -ne 14) { throw "Unexpected launch-graph case count in $PSScriptRoot/suite.psd1" }
if ($Inputs.Count) { throw 'launch-graph uses only its frozen fixtures.' }
$focused = $PSBoundParameters.ContainsKey('CaseId')
$selected = @($suite.Cases | Where-Object { !$focused -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "Unknown launch-graph/$CaseId in $PSScriptRoot/suite.psd1" }
# Graphs are immutable in-memory vectors. No filesystem scratch is needed.
$caseRoot = $null
$rows = [Collections.Generic.List[object]]::new()
foreach ($entry in $selected) {
    try {
        $diagnostics = & $entry.File -Inputs $Inputs -CaseRoot $caseRoot
        if (!$?) { throw 'Graph case exited unsuccessfully.' }
        if ($null -ne $diagnostics) { $diagnostics | Out-Host }
    } catch {
        throw "launch-graph/$($entry.Id) [$($entry.File)] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
    }
    $rows.Add([pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' })
    if ($LegacyRows) { "PASS $($entry.Id)" }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = $rows.ToArray()
}
