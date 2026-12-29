#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Name -cne 'rendering-frames' -or $suite.Cases.Count -ne 4) {
    throw 'rendering-frames suite.psd1 has an unexpected case inventory'
}
$selected = @($suite.Cases | Where-Object { !$CaseId -or $_.Id -ceq $CaseId })
if (!$selected.Count) { throw "rendering-frames suite.psd1 has no case '$CaseId'" }
$results = [Collections.Generic.List[object]]::new()
Set-StrictMode -Version Latest
. "$PSScriptRoot/review.ps1"
$paths = @{
    'blank-window'='BlankValidationDirectory'
    'movement-window'='ValidationDirectory'
    'contact-after-movement'='ValidationDirectory'
    'held-frame-pair'='ControlValidationDirectory'
}
foreach ($key in $Inputs.psbase.Keys) {
    if ($key -cnotin @('Role','BlankValidationDirectory','ValidationDirectory','ControlValidationDirectory') -or
        $Inputs[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($Inputs[$key])) {
        throw "rendering-frames invalid input '$key'"
    }
}
$snapshots = @{}
foreach ($spec in $selected) {
    try {
        if ($CaseId -and $Inputs.ContainsKey('Role') -and (
            ($CaseId -ceq 'held-frame-pair' -and $Inputs.Role -cne 'A') -or
            ($CaseId -ceq 'blank-window' -and $Inputs.Role -cne 'Blank'))) {
            throw "Conflicting role for $CaseId"
        }
        $key = $paths[$spec.Id]
        $path = if ($Inputs.ContainsKey($key)) { $Inputs[$key] } else { $Inputs['ValidationDirectory'] }
        if (!$path) { throw "Supply $key for this review" }
        $role = switch ($spec.Id) {
            'blank-window' { 'Blank' }
            'held-frame-pair' { 'A' }
            default { if ($Inputs.ContainsKey('Role')) { $Inputs.Role } else { 'A' } }
        }
        if ($spec.Id -ne 'blank-window' -and $role -cnotin 'A','B','BClean','BCrash') { throw 'Invalid client role' }
        $cacheKey = "$role/$path"
        if (!$snapshots.ContainsKey($cacheKey)) {
            $snapshots[$cacheKey] = Read-FrameSnapshot $path $role
        }
        $snapshot = $snapshots[$cacheKey]
        $report = $snapshot.Report
        if ($report.Contains('reason')) { throw $report.reason }
        $evidence = & $spec.File $snapshot
        if ($evidence.status -cne 'needs-human-inspection') {
            if ($spec.Id -ceq 'held-frame-pair') { throw "$($evidence.criteria) $($evidence.reason)" }
            throw $evidence.reason
        }
        # The master keeps only completed IDs. Keep the visual status and file digests visible.
        $images = if ($spec.Id -ceq 'held-frame-pair') { $evidence.images } else { $evidence }
        foreach ($image in $images) {
            if ($image.status -ceq 'needs-human-inspection') {
                Write-Host ("rendering-frames/$($spec.Id) run=$($report.runId) role=$role " +
                    "needs-human-inspection $($image.png) sha256=$($image.pixels.sha256)")
            }
        }
        $results.Add([pscustomobject]@{
            Id=$spec.Id; File=$spec.File; Result='pass'; Role=$role; RunId=$report.runId
            SessionId=$report.sessionId; Process=$report.process; Pid=$report.pid; Evidence=$evidence
        })
    } catch {
        throw ("rendering-frames/" + $spec.Id + " [$($spec.File)] " + $_.Exception.Message)
    }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = $(if ($CaseId) { 'case' } else { 'suite' })
    Result = 'pass'
    Cases = $results.ToArray()
}
