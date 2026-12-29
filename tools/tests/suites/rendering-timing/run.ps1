#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string]$CaseId, [hashtable]$Inputs = @{})
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../suite-registry.ps1"
$suite = Read-RegisteredSuite $PSScriptRoot
if ($suite.Name -cne 'rendering-timing' -or ($suite.Cases.Id -join '|') -cne 'authority-timing|client-timing') {
    throw "Invalid rendering-timing inventory in $PSScriptRoot/suite.psd1."
}
$selector = $suite.Name
if ($CaseId) { $selector += "/$CaseId" }
$selection = Resolve-SuiteSelection -Suites @($suite) -Selectors @($selector)
if ($Inputs.psbase.Count -ne 1 -or @($Inputs.psbase.Keys)[0] -cne 'ManifestPath' -or
    $Inputs.ManifestPath -isnot [string] -or [string]::IsNullOrWhiteSpace($Inputs.ManifestPath)) {
    throw "$selector requires exactly one input named ManifestPath containing a file path."
}

. "$PSScriptRoot/../../../live/performance.ps1"
try {
    # A case still needs the whole matched run. Read all three captures only once,
    # including identity, isolation, loss, window coverage and sample availability.
    $manifest = Read-LivePerformanceManifest $Inputs.ManifestPath
    $roles = Get-LivePerformanceRoles -Manifest $manifest -EvidenceOnly
    if (!$roles.authority -or $roles.clients.Count -ne 2) { throw 'An authority and two clients are required.' }
    $problems = @(foreach ($role in (@($roles.authority) + $roles.clients)) {
        if ($role.verdict -cne 'Ready') { "Process $($role.process) $($role.verdict). $($role.reason)" }
    })
    if ($problems.Count) { throw ($problems -join ' ') }
} catch {
    throw "$selector [$PSScriptRoot/run.ps1] $($_.Exception.Message)"
}

$results = foreach ($entry in $selection.Cases) {
    try {
        $expected = @(if ($entry.Id -ceq 'authority-timing') { $manifest.authority.process } else { $manifest.clients.process })
        $evidence = @(& $entry.File -Manifest $manifest -Roles $roles)
        if ($evidence.Count -ne $expected.Count) { throw 'Missing or unexpected timing result.' }
        for ($i = 0; $i -lt $evidence.Count; $i++) {
            $grade = $evidence[$i]
            if ($grade -isnot [Collections.IDictionary] -or $grade.process -ne $expected[$i]) {
                throw 'Timing result does not match its original process.'
            }
            if ($grade.verdict -isnot [string] -or $grade.verdict -cne 'Pass') {
                throw "Process $($grade.process) $($grade.verdict). $($grade.reason)"
            }
        }
        [pscustomobject]@{
            Id = $entry.Id; File = $entry.File; Result = 'pass'
            RunId = $manifest.runId; SessionId = $manifest.sessionId
            ClientProfile = $manifest.clientProfile; Evidence = $evidence
        }
    } catch {
        throw "rendering-timing/$($entry.Id) [$($entry.File)] $($_.Exception.Message)"
    }
}
[pscustomobject]@{
    Suite = $suite.Name
    Scope = if ($CaseId) { 'case' } else { 'suite' }
    Result = 'pass'
    Cases = @($results)
}
