#Requires -Version 7.2
# A full run uses the native ABI launcher. A single check replays only its
# original evidence, using RunId, ReceiptSha256 and (for Cargo) WorkerLogSha256.
[CmdletBinding()]
param([string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$registered = Read-RegisteredSuite $PSScriptRoot
$selector = 'native-abi'
if ($PSBoundParameters.ContainsKey('CaseId')) { $selector += "/$CaseId" }
$selection = Resolve-SuiteSelection @($registered) @($selector)
# The launcher executes these six checks. A manifest change cannot claim another.
$ids = 'guest-inventory','guest-wire-order','guest-recovery-totals','guest-terminal','worker-unit-tests','worker-case-coverage'
if (($registered.Cases.Id -join '/') -cne ($ids -join '/')) { throw 'Native ABI case inventory differs.' }
foreach ($entry in $registered.Cases) {
    if ($entry.File -cne (Join-Path $PSScriptRoot "cases/$($entry.Id).ps1")) {
        throw "Native ABI case path differs for $($entry.Id)."
    }
}

function Invoke-AbiMatrix([hashtable] $Options, [hashtable] $Proof) {
    foreach ($key in $Options.psbase.Keys) {
        if ($key -isnot [string] -or $key -cnotin 'Offline','KeepRuns','RunLabel') { throw "Unknown native-abi input '$key'." }
    }
    $receipt = $null
    . "$PSScriptRoot/../../../wreckshop.ps1" -Command abi @Options
    if (!$receipt -or $receipt.result -cne 'pass' -or $receipt.exitCode -ne 0 -or
        $receipt.counts.expectedGuests -le 0 -or $receipt.counts.guests -ne $receipt.counts.expectedGuests -or
        $receipt.counts.passedGuests -ne $receipt.counts.expectedGuests -or $receipt.counts.expected -le 0 -or
        $receipt.counts.executed -ne $receipt.counts.expected -or $receipt.counts.passed -ne $receipt.counts.expected) {
        throw 'Native ABI matrix did not produce a complete passing receipt.'
    }
    $Proof.RunId = $receipt.run
    $Proof.ReceiptSha256 = (Get-FileHash -LiteralPath "$($matrixPaths.validation)/result.json").Hash
    $Proof.WorkerLogSha256 = $receipt.workerLogSha256
}

$oldModulePath = $env:PSModulePath
try {
    if ($CaseId) {
        . "$PSScriptRoot/../../../discovery.ps1"
        . "$PSScriptRoot/../../../runs.ps1"
        . "$PSScriptRoot/../../abi.ps1"
        . "$PSScriptRoot/replay.ps1"
        Invoke-AbiEvidenceCase $selection.Cases[0] $Inputs
        $proof = $Inputs
    } else {
        $proof = @{}
        Invoke-AbiMatrix $Inputs $proof | Out-Host
    }
    $rows = @(foreach ($entry in $selection.Cases) {
        [pscustomobject]@{
            Id = $entry.Id; File = $entry.File; Result = 'pass'
            Run = $proof.RunId; ReceiptSha256 = $proof.ReceiptSha256; WorkerLogSha256 = $proof.WorkerLogSha256
        }
    })
    $verdict = [pscustomobject]@{
        Suite = $selection.Name; Scope = if ($CaseId) { 'case' } else { 'suite' }
        Result = 'pass'; Cases = $rows
    }
    . "$PSScriptRoot/../native-evidence.ps1"
    Save-NativeSuiteEvidence $selection $verdict
    $verdict
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
catch { throw "$selector [$PSScriptRoot/suite.psd1] $($_.Exception.Message)" }
finally { $env:PSModulePath = $oldModulePath }
