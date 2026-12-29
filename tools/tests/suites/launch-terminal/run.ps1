#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Cases.Count -ne 9) { throw "Unexpected launch-terminal case count in $PSScriptRoot/suite.psd1" }
if ($Inputs.Count) { throw 'launch-terminal uses only its frozen fixtures.' }
$focused = $PSBoundParameters.ContainsKey('CaseId')
$selected = @($suite.Cases | Where-Object { !$focused -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "Unknown launch-terminal/$CaseId in $PSScriptRoot/suite.psd1" }
# All writes are mocked. Supply a distinct ignored path to each publication double.
$runRoot = [IO.Path]::GetFullPath("$PSScriptRoot/../../../../.data/testing/launch-terminal/$([guid]::NewGuid().ToString('N'))")
$rows = foreach ($entry in $selected) {
    try {
        $caseRoot = Join-Path $runRoot $entry.Id
        $diagnostics = & $entry.File -Inputs $Inputs -CaseRoot $caseRoot
        if (!$?) { throw 'Terminal case exited unsuccessfully.' }
        if ($null -ne $diagnostics) { $diagnostics | Out-Host }
    } catch {
        throw "launch-terminal/$($entry.Id) [$($entry.File)] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
    }
    [pscustomobject]@{ Id = $entry.Id; File = $entry.File; Result = 'pass' }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = @($rows)
}
