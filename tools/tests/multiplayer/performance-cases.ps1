#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/performance.ps1"

function New-PerformanceFixture([int]$Process, [string]$Role, [hashtable]$Changes = @{}) {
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
        if ($Changes.ContainsKey($index)) {
            foreach ($name in $Changes[$index].Keys) { $row[$name] = $Changes[$index][$name] }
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

function Copy-PerformanceCapture($Lines, [int]$Index, [hashtable]$Changes) {
    $copy = [Collections.Generic.List[string]]::new($Lines)
    $row = ConvertFrom-Json -AsHashtable $copy[$Index]
    foreach ($name in $Changes.Keys) { $row[$name] = $Changes[$name] }
    $copy[$Index] = $row | ConvertTo-Json -Compress -Depth 5
    return ,$copy
}

$expected = [ordered]@{
    baseline = @('Pass', 'Pass', 'Stage 1 server timing gates met.', 'Stage 1 client timing gates met.')
    noFooter = @('Unavailable', 'Pass', 'Capture is missing its completion footer.', 'Stage 1 client timing gates met.')
    writerGap = @('Unavailable', 'Pass', 'Capture contains dropped records.', 'Stage 1 client timing gates met.')
    hiddenGap = @('Fail', 'Pass', 'Nonconsecutive capture sequence.', 'Stage 1 client timing gates met.')
    wrongProcess = @('Pass', 'Fail', 'Stage 1 server timing gates met.', 'Capture identity mismatch.')
    duplicateFrame = @('Pass', 'Fail', 'Stage 1 server timing gates met.', 'Duplicate or nonconsecutive frame identity.')
    withheldPresentation = @('Pass', 'Unavailable', 'Stage 1 server timing gates met.', 'Required frame measurements are unavailable.')
    insufficientInput = @('Pass', 'Unavailable', 'Stage 1 server timing gates met.', 'Input-to-visible sample count differs from the frozen requirement.')
    latencyMiss = @('Pass', 'Fail', 'Stage 1 server timing gates met.', 'Presentation cadence, stall or input latency gate failed.')
    wrongExtent = @('Pass', 'Fail', 'Stage 1 server timing gates met.', 'Client renderExtent differs from the frozen profile.')
    debt = @('Fail', 'Pass', '60 Hz cadence or boundary debt gate failed.', 'Stage 1 client timing gates met.')
    slowAuthority = @('Fail', 'Pass', 'Critical-work p99 exceeds one tick.', 'Stage 1 client timing gates met.')
    headroomMiss = @('Pass', 'Pass', 'Stage 1 server timing gates met.', 'Stage 1 client timing gates met.')
    oneSecond = @('Pass', 'Fail', 'Stage 1 server timing gates met.', 'Presentation timing does not cover the complete sample window.')
    exactly99 = @('Pass', 'Pass', 'Stage 1 server timing gates met.', 'Stage 1 client timing gates met.')
    below99 = @('Pass', 'Fail', 'Stage 1 server timing gates met.', 'Presentation cadence, stall or input latency gate failed.')
    unreviewed = @('Unavailable', 'Unavailable', 'Independent prerequisite evidence missing: gatesFrozen.', 'Independent prerequisite evidence missing: gatesFrozen.')
    shortWindow = @('Pass', 'Unavailable', 'Stage 1 server timing gates met.', 'The fixed 60-second window is not covered.')
}

$server = New-PerformanceFixture 1 authority
$clientA = New-PerformanceFixture 2 client
$clientB = New-PerformanceFixture 3 client
$changes = @{}
for ($index = 1; $index -le 3600; $index++) {
    $changes[$index] = @{ presentIntervalNs = @{ value = 16500000 } }
}
for ($index = 1; $index -le 36; $index++) { $changes[$index].presentIntervalNs.value = 33333334 }
$at99 = New-PerformanceFixture 3 client $changes
$passed = 0
foreach ($case in $expected.Keys) {
    $manifest = New-PerformanceManifest
    $captures = @{ server = $server; A = $clientA; B = $clientB }
    switch ($case) {
        noFooter { $captures.server = $server.GetRange(0, $server.Count - 1) }
        writerGap {
            $copy = [Collections.Generic.List[string]]::new($server)
            $copy[21] = '{"kind":"gap","firstSequence":21,"lastSequence":21}'
            $copy[$copy.Count - 1] = '{"kind":"end","attempted":3601,"written":3600,"droppedRecords":1}'
            $captures.server = $copy
        }
        hiddenGap {
            $copy = [Collections.Generic.List[string]]::new($server)
            $copy.RemoveAt(21)
            $captures.server = $copy
        }
        wrongProcess { $captures.B = $clientA }
        duplicateFrame { $captures.B = Copy-PerformanceCapture $clientB 101 @{ frame = 999 } }
        withheldPresentation { $captures.B = Copy-PerformanceCapture $clientB 101 @{ presentIntervalNs = @{ unavailable = 'unsupported' } } }
        insufficientInput { $manifest.clients[1].inputSamples = 3 }
        latencyMiss { $captures.B = Copy-PerformanceCapture $clientB 101 @{ inputToVisibleNs = @{ value = 151000000 } } }
        wrongExtent { $captures.B = Copy-PerformanceCapture $clientB 101 @{ renderExtent = @{ value = @(640, 360) } } }
        debt { $captures.server = Copy-PerformanceCapture $server 3601 @{ scheduled = 4501; debt = 1 } }
        slowAuthority {
            $slow = @{}
            for ($index = 1; $index -le 37; $index++) { $slow[$index] = @{ criticalWorkNs = @{ value = 16666667 } } }
            $captures.server = New-PerformanceFixture 1 authority $slow
        }
        headroomMiss {
            $cost = @{}
            for ($index = 1; $index -le 37; $index++) { $cost[$index] = @{ criticalWorkNs = @{ value = 13333334 } } }
            $captures.server = New-PerformanceFixture 1 authority $cost
        }
        oneSecond { $captures.B = Copy-PerformanceCapture $clientB 101 @{ presentIntervalNs = @{ value = 1000000000 } } }
        exactly99 { $captures.B = $at99 }
        below99 { $captures.B = Copy-PerformanceCapture $at99 38 @{ presentIntervalNs = @{ value = 33333334 } } }
        unreviewed { $manifest.evidence.gatesFrozen = $false }
        shortWindow { $manifest.clients[1].startNs += 100000000 }
    }
    $report = Measure-LivePerformance $manifest -ReadLines { param($path) $captures[$path] }
    $actual = @($report.headlessServer.verdict, $report.normalClient.verdict, $report.headlessServer.reason,
        $report.normalClient.processes[1].reason)
    if (($actual -join '|') -cne ($expected[$case] -join '|') -or $report.crowdedClient.verdict -cne 'Unavailable' -or
        @($report.stretch.Values | Where-Object verdict -eq 'Unavailable').Count -ne 5) {
        throw "$case expected $($expected[$case] -join ' / '), observed $($actual -join ' / ')."
    }
    if ($case -eq 'baseline' -and ($report.headlessServer.window.completed -ne 3600 -or
        $report.headlessServer.headroomTarget -ne 'Pass' -or
        $report.normalClient.processes[1].metrics.gpuTimeNs.unavailable.unsupported -ne 3600)) {
        throw 'Unexpected baseline timing counts.'
    }
    if ($case -eq 'headroomMiss' -and $report.headlessServer.headroomTarget -ne 'Fail') { throw 'Expected separate headroom failure.' }
    if ($case -eq 'oneSecond') {
        $ledger = $report.normalClient.processes[1].stallLedger
        if ($ledger.Count -ne 1 -or $ledger[0].source -ne 'presentIntervalNs' -or $ledger[0].id -ne 1000 -or
            $ledger[0].durationNs -ne 1000000000) { throw 'One-second stall is missing or incorrectly attributed.' }
    }
    if ($case -eq 'exactly99' -and $report.normalClient.processes[1].onTime -ne 3564) { throw 'Unexpected 99% boundary count.' }
    $passed++
}
"Performance fixture: $passed/$($expected.Count) cases passed."

& "$PSScriptRoot/h11-functional-cases.ps1"
