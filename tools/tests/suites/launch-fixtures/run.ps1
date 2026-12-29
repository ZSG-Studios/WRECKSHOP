#Requires -Version 7.2
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{}, [switch] $LegacyOutput)
$ErrorActionPreference = 'Stop'
if ($Inputs.Count) { throw 'launch-fixtures uses only the reviewed offline producers.' }
. "$PSScriptRoot/../../suite-registry.ps1"
. "$PSScriptRoot/fixtures.ps1"
$manifest = Read-RegisteredSuite $PSScriptRoot
$expected = @(
    'graph-row-order','compare-row-order','observations-and-projection-rows','trace-verdicts'
    'performance-and-h11-rows','impairment-row-order','pins-run-summary','rejoin-plans-and-receipts'
)
if ($manifest.Cases.Count -ne 8 -or ($manifest.Cases.Id -join '|') -cne ($expected -join '|')) {
    throw "launch-fixtures producer inventory differs in $PSScriptRoot/suite.psd1"
}
$single = $PSBoundParameters.ContainsKey('CaseId')
if ($single -and $CaseId -cnotin $expected) { throw "Unknown launch-fixtures/$CaseId in $PSScriptRoot/suite.psd1" }
$failed = [Collections.Generic.List[string]]::new()
$rows = [Collections.Generic.List[object]]::new()
$root = [IO.Path]::GetFullPath("$PSScriptRoot/../../../..")
$multiplayer = Join-Path $root 'tools/tests/multiplayer'
foreach ($entry in $manifest.Cases) {
    if ($single -and $entry.Id -cne $CaseId) { continue }
    $family = $entry.Id.Split('-')[0]
    $target = if ($family -ceq 'observations') { 'observations.ps1' } else { "$family-cases.ps1" }
    $observed = [Collections.Generic.List[object]]::new()
    Push-Location -LiteralPath $root
    try {
        $output = @(& $entry.File -Producer (Join-Path $multiplayer $target) -Observed $observed)
        if (!$?) { throw 'Fixture case exited unsuccessfully.' }
        if (!$output.Count -or @($output | Where-Object { $_ -isnot [string] -or $_ -cnotlike "PASS $family*" }).Count) {
            throw 'Fixture did not return the expected transcript.'
        }
        $rows.Add([pscustomobject]@{
            Id=$entry.Id; File=$entry.File; Result='pass'; Family=$family; Producer=$target
        })
        if ($LegacyOutput) { $output }
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $label = "launch-fixtures/$($entry.Id) [$($entry.File)] ($target)"
        $failed.Add("$label $($_.Exception.Message)")
        foreach ($row in $observed) {
            if ($row -is [Management.Automation.ErrorRecord]) { Write-Error -ErrorAction Continue -ErrorRecord $row }
            elseif ($LegacyOutput) { "OBSERVED $family $row" }
            else { Write-Host "OBSERVED $family $row" }
        }
        $failure = "FAIL ${family}: $label $($_.Exception.Message)"
        if ($LegacyOutput) { $failure } else { Write-Host $failure }
        Write-Error -ErrorAction Continue -ErrorRecord $_
    } finally {
        Pop-Location
    }
}
if ($failed.Count) { throw "Offline multiplayer fixture suites failed: $($failed -join ', ')." }
[pscustomobject]@{
    Suite='launch-fixtures'; Scope=if ($single) { 'case' } else { 'suite' }
    Result='pass'; Cases=$rows.ToArray()
}
