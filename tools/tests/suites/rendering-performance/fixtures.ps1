#Requires -Version 7.2
function New-PerformanceFixture([int]$Process, [string]$Role, [switch]$DeadlineBoundary) {
    $lines = [Collections.Generic.List[string]]::new()
    $header = @{ kind = 'capture'; schemaVersion = 1; runId = 11; sessionId = 22; process = $Process; role = $Role }
    $lines.Add(($header | ConvertTo-Json -Compress))
    $boundary = 15000000000L
    $sequence = 0
    for ($index = 0; $index -le 3600; $index++) {
        $sequence++
        $stamp = $boundary + [long][decimal]::Floor($index * 1000000000d / 60)
        if ($Role -eq 'authority') {
            $row = @{
                kind = 'tick'; sequence = $sequence; elapsedNs = $stamp; tick = 900 + $index
                scheduled = 900 + $index; completed = 900 + $index; debt = 0
                criticalWorkNs = @{ value = 8000000 }
            }
        } else {
            $inputMetric = if ($index -in @(100, 200)) { @{ value = 55000000 } } else { @{ unavailable = 'notSampled' } }
            $row = @{
                kind = 'frame'; sequence = $sequence; elapsedNs = $stamp; frame = 900 + $index
                epoch = 1; confirmedTick = 900 + $index
                appIntervalNs = @{ value = 16666666 }; cpuTimeNs = @{ value = 6000000 }
                inputSampleNs = @{ unavailable = 'notSampled' }; gpuTimeNs = @{ unavailable = 'unsupported' }
                presentIntervalNs = @{ value = 16666666 }; inputToVisibleNs = $inputMetric
                renderExtent = @{ value = @(1280, 720) }; outputExtent = @{ value = @(1280, 720) }
                qualityProfile = @{ value = 2 }; displayMillihz = @{ value = 60000 }
            }
        }
        if ($DeadlineBoundary -and $index -gt 0) {
            $row.presentIntervalNs.value = if ($index -le 36) { 33333334 } else { 16500000 }
        }
        $lines.Add(($row | ConvertTo-Json -Compress -Depth 5))
    }
    $lines.Add('{"kind":"end","attempted":3601,"written":3601,"droppedRecords":0}')
    return ,$lines
}

function New-PerformanceManifest {
    @{
        schemaVersion = 1; runId = 11; sessionId = 22; scope = 'windows-live'; clientProfile = 'minimum'
        authority = @{ path = 'server'; process = 1; startNs = 15000000000L }
        clients = @(
            @{ path = 'A'; process = 2; startNs = 15000000000L; epoch = 1; qualityProfile = 2; inputSamples = 2 }
            @{ path = 'B'; process = 3; startNs = 15000000000L; epoch = 1; qualityProfile = 2; inputSamples = 2 }
        )
        evidence = @{
            gatesFrozen = $true; workloadVerified = $true; artifactsMatched = $true
            functionalRecoveryPassed = $true; timingIsolationVerified = $true
            presentationVerified = $true; inputToVisibleVerified = $true
        }
    }
}

function Set-PerformanceSample($Lines, [int]$Index, [hashtable]$Changes) {
    $row = ConvertFrom-Json -AsHashtable $Lines[$Index]
    foreach ($name in $Changes.Keys) { $row[$name] = $Changes[$name] }
    $Lines[$Index] = $row | ConvertTo-Json -Compress -Depth 5
}

function Get-PerformanceDeadlineFixture($Cache) {
    if (!$Cache.ContainsKey('Deadline')) {
        $Cache.Deadline = New-PerformanceFixture 3 client -DeadlineBoundary
    }
    return ,([Collections.Generic.List[string]]::new($Cache.Deadline))
}

function Assert-PerformanceRefusal([string]$ExpectedReason, [scriptblock]$Action) {
    $reason = try { $null = & $Action; '' } catch { $_.Exception.Message }
    if ($reason -cne $ExpectedReason) { throw "Expected '$ExpectedReason', observed '$reason'." }
}

function Assert-PerformanceReport {
    param(
        $Manifest, $Captures,
        [string]$Server = 'Pass', [string]$ServerReason = 'Stage 1 server timing gates met.',
        [string]$Client = 'Pass', [string]$ClientReason = 'Stage 1 client timing gates met.'
    )
    $report = Measure-LivePerformance $Manifest -ReadLines { param($path) $Captures[$path] }
    $actual = @($report.headlessServer.verdict, $report.normalClient.verdict, $report.headlessServer.reason,
        $report.normalClient.processes[1].reason)
    $expected = @($Server, $Client, $ServerReason, $ClientReason)
    if (($actual -join '|') -cne ($expected -join '|') -or $report.crowdedClient.verdict -cne 'Unavailable' -or
        @($report.stretch.Values | Where-Object verdict -eq 'Unavailable').Count -ne 5) {
        throw "Expected $($expected -join ' / '), observed $($actual -join ' / ')."
    }
    $report
}
