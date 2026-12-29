#Requires -Version 7.2
[CmdletBinding()]
param([string]$ManifestPath)

function Get-PerformanceInteger($Value, [string]$Name) {
    if ($Value -isnot [int] -and $Value -isnot [long] -and $Value -isnot [uint64] -and
        $Value -isnot [System.Numerics.BigInteger]) {
        throw "Expected an unsigned integer for $Name."
    }
    if ($Value -lt 0 -or $Value -gt [uint64]::MaxValue) {
        throw "Unsigned integer out of range for $Name."
    }
    [decimal]$Value
}

function Read-PerformanceCapture($Lines, $Manifest, $Spec, [string]$Role) {
    $sequence = [decimal]0
    $written = [decimal]0
    $elapsed = [decimal]0
    $lastId = $null
    $loss = [Collections.Generic.List[object]]::new()
    $samples = [Collections.Generic.List[object]]::new()
    $header = $false
    $finished = $false
    $kind = if ($Role -ceq 'authority') { 'tick' } else { 'frame' }
    foreach ($line in $Lines) {
        if ($finished) { throw 'Unexpected record after end.' }
        $row = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 8 -ErrorAction Stop
        if ($row -isnot [Collections.IDictionary]) { throw 'Expected a JSON object.' }
        if (!$header) {
            if ($row.kind -cne 'capture' -or (Get-PerformanceInteger $row.schemaVersion schemaVersion) -ne 1 -or
                $row.role -cne $Role -or (Get-PerformanceInteger $row.runId runId) -ne $Manifest.runId -or
                (Get-PerformanceInteger $row.sessionId sessionId) -ne $Manifest.sessionId -or
                (Get-PerformanceInteger $row.process process) -ne $Spec.process) {
                throw 'Capture identity mismatch.'
            }
            $header = $true
            continue
        }
        if ($row.kind -ceq 'gap') {
            $first = Get-PerformanceInteger $row.firstSequence firstSequence
            $last = Get-PerformanceInteger $row.lastSequence lastSequence
            if ($first -ne ($sequence + 1) -or $last -lt $first) { throw 'Invalid gap range.' }
            $loss.Add(@{ firstSequence = $first; lastSequence = $last })
            $sequence = $last
            continue
        }
        if ($row.kind -ceq 'end') {
            if ((Get-PerformanceInteger $row.attempted attempted) -ne $sequence -or
                (Get-PerformanceInteger $row.written written) -ne $written -or
                (Get-PerformanceInteger $row.droppedRecords droppedRecords) -ne ($sequence - $written)) {
                throw 'Capture footer counts do not reconcile.'
            }
            $finished = $true
            continue
        }
        if ($row.kind -cne $kind -and $row.kind -cne 'link') { throw 'Unexpected sample kind.' }
        if ((Get-PerformanceInteger $row.sequence sequence) -ne ($sequence + 1)) {
            throw 'Nonconsecutive capture sequence.'
        }
        $sequence++
        $written++
        $stamp = Get-PerformanceInteger $row.elapsedNs elapsedNs
        if ($stamp -lt $elapsed) { throw 'Local clock went backwards.' }
        $elapsed = $stamp
        if ($row.kind -ceq $kind) {
            $id = Get-PerformanceInteger $row[$kind] $kind
            if ($null -ne $lastId -and ($id -le $lastId -or
                ($loss.Count -eq 0 -and $id -ne ($lastId + 1)))) {
                throw "Duplicate or nonconsecutive $kind identity."
            }
            $lastId = $id
            $samples.Add($row)
        }
    }
    @{
        finished = $finished
        samples = $samples
        droppedRecords = $sequence - $written
        gaps = $loss
    }
}

function Get-PerformanceMetric($Row, [string]$Name) {
    $metric = $Row[$Name]
    if ($metric -isnot [Collections.IDictionary] -or $metric.Count -ne 1) {
        throw "Missing or malformed metric $Name."
    }
    if ($metric.Contains('value')) { return @{ value = $metric.value } }
    if ($metric.unavailable -cnotin @('notSampled', 'unsupported', 'notApplicable', 'pending', 'disabled')) {
        throw "Unknown availability for $Name."
    }
    @{ unavailable = $metric.unavailable }
}

function Get-PerformanceSeries($Rows, [string]$Name) {
    $values = [Collections.Generic.List[decimal]]::new()
    $unavailable = @{}
    foreach ($row in $Rows) {
        $metric = Get-PerformanceMetric $row $Name
        if ($metric.Contains('value')) {
            $values.Add((Get-PerformanceInteger $metric.value $Name))
        } else {
            $unavailable[$metric.unavailable]++
        }
    }
    $values.Sort()
    $summary = $null
    if ($values.Count) {
        $summary = [ordered]@{}
        foreach ($percentile in @(@('median', .50d), @('p95', .95d), @('p99', .99d), @('p999', .999d))) {
            $summary[$percentile[0]] = $values[[int][decimal]::Ceiling($percentile[1] * $values.Count) - 1]
        }
        $summary.worst = $values[$values.Count - 1]
    }
    @{ samples = $values.Count; unavailable = $unavailable; statisticsNs = $summary; values = $values }
}

function Get-PerformanceWindow($Rows, [decimal]$Start, [decimal]$BoundaryLimitNs) {
    $end = $Start + 60000000000d
    $before = $null
    $after = $null
    $window = [Collections.Generic.List[object]]::new()
    foreach ($row in $Rows) {
        if ($row.elapsedNs -le $Start) { $before = $row }
        if ($row.elapsedNs -gt $Start -and $row.elapsedNs -le $end) { $window.Add($row) }
        if ($row.elapsedNs -ge $end) { $after = $row; break }
    }
    if (!$before -or !$after -or !$window.Count -or
        ($Start - $before.elapsedNs) -gt $BoundaryLimitNs -or
        ($after.elapsedNs - $end) -gt $BoundaryLimitNs) { return }
    @{ before = $before; after = $after; rows = $window }
}

function Get-PerformanceStalls($Rows, [decimal]$Start, [string]$Kind) {
    $end = $Start + 60000000000d
    $previous = $null
    $measurements = if ($Kind -ceq 'tick') { @('criticalWorkNs') } else { @('appIntervalNs', 'presentIntervalNs') }
    foreach ($row in $Rows) {
        if ($previous -and $row.elapsedNs -ge $Start -and $previous.elapsedNs -le $end) {
            $gap = [decimal]$row.elapsedNs - $previous.elapsedNs
            if ($gap -ge 1000000000d) {
                @{
                    source = 'publicationGap'; firstId = $previous[$Kind]; lastId = $row[$Kind]
                    fromElapsedNs = $previous.elapsedNs; throughElapsedNs = $row.elapsedNs; durationNs = $gap
                }
            }
        }
        if ($row.elapsedNs -gt $end) { break }
        if ($row.elapsedNs -ge $Start) {
            foreach ($name in $measurements) {
                $metric = Get-PerformanceMetric $row $name
                if (!$metric.Contains('value')) { continue }
                $value = Get-PerformanceInteger $metric.value $name
                if ($value -ge 1000000000d) {
                    @{ source = $name; id = $row[$Kind]; publishedElapsedNs = $row.elapsedNs; durationNs = $value }
                }
            }
        }
        $previous = $row
    }
}

function Test-AuthorityPerformance($Window, $Result) {
    $previous = $null
    foreach ($row in (@($Window.before) + $Window.rows.ToArray() + @($Window.after | Where-Object {
        $_.sequence -ne $Window.rows[$Window.rows.Count - 1].sequence
    }))) {
        $scheduled = Get-PerformanceInteger $row.scheduled scheduled
        $completed = Get-PerformanceInteger $row.completed completed
        $debt = Get-PerformanceInteger $row.debt debt
        if ($debt -ne ($scheduled - $completed) -or ($previous -and
            ($completed -ne ($previous.completed + 1) -or $scheduled -lt $previous.scheduled))) {
            $Result.verdict = 'Fail'
            $Result.reason = 'Tick counters or debt do not reconcile.'
            return
        }
        $previous = $row
    }

    $before = $Window.before
    $after = $Window.after
    $lastMeasured = $Window.rows[$Window.rows.Count - 1]
    $elapsed = [decimal]$after.elapsedNs - $before.elapsedNs
    $scheduledDelta = [decimal]$after.scheduled - $before.scheduled
    $completedDelta = [decimal]$after.completed - $before.completed
    $measuredScheduled = [decimal]$lastMeasured.scheduled - $before.scheduled
    $measuredCompleted = [decimal]$lastMeasured.completed - $before.completed
    $Result.window = @{
        firstTick = $before.tick; lastTick = $after.tick; elapsedNs = $elapsed
        scheduled = $scheduledDelta; completed = $completedDelta
        openingDebt = $before.debt; closingDebt = $after.debt
        completedHz = $completedDelta * 1000000000d / $elapsed
        measuredLastTick = $lastMeasured.tick
        measuredScheduled = $measuredScheduled; measuredCompleted = $measuredCompleted
        measuredClosingDebt = $lastMeasured.debt
    }
    # Adjacent boundary samples can straddle one fractional 60 Hz tick.
    if ($completedDelta -lt 3600 -or $before.debt -ne 0 -or $after.debt -ne 0 -or
        [decimal]::Abs($scheduledDelta * 1000000000d - $elapsed * 60) -gt 1000000000d) {
        $Result.verdict = 'Fail'
        $Result.reason = '60 Hz cadence or boundary debt gate failed.'
        return
    }
    if ($measuredScheduled -ne 3600 -or $measuredCompleted -ne 3600 -or $lastMeasured.debt -ne 0) {
        $Result.verdict = 'Fail'
        $Result.reason = 'The measured 60 seconds must contain 3600 scheduled and completed ticks with zero closing debt.'
        return
    }
    $work = Get-PerformanceSeries $Window.rows criticalWorkNs
    [void]$work.Remove('values')
    $Result.criticalWork = $work
    if ($work.samples -ne $Window.rows.Count) {
        $Result.reason = 'Required critical-work samples are unavailable.'
        return
    }
    $minimum = $work.statisticsNs.p99 * 60 -le 1000000000d
    $Result.headroomTarget = if ($work.statisticsNs.p99 * 60 -le 800000000d) { 'Pass' } else { 'Fail' }
    $Result.verdict = if ($minimum) { 'Pass' } else { 'Fail' }
    $Result.reason = if ($minimum) { 'Stage 1 server timing gates met.' } else { 'Critical-work p99 exceeds one tick.' }
}

function Test-ClientPerformance($Window, $Manifest, $Spec, $Result) {
    $target = $Manifest.clientProfile -ceq 'target'
    $extent = if ($target) { @(1920, 1080) } else { @(1280, 720) }
    $fps = if ($target) { 60 } else { 30 }
    $stallLimit = if ($target) { 50000000d } else { 100000000d }
    $latencyLimit = if ($target) { 100000000d } else { 150000000d }
    $Result.window = @{ firstFrame = $Window.rows[0].frame; lastFrame = $Window.rows[$Window.rows.Count - 1].frame }
    $Result.metrics = @{}
    foreach ($name in @('appIntervalNs', 'cpuTimeNs', 'inputSampleNs', 'gpuTimeNs', 'presentIntervalNs', 'inputToVisibleNs')) {
        $series = Get-PerformanceSeries $Window.rows $name
        [void]$series.Remove('values')
        $Result.metrics[$name] = $series
    }
    $complete = $true
    $onTime = 0
    $misses = [Collections.Generic.List[object]]::new()
    $cluster = $null
    $presentSum = 0d
    foreach ($frame in $Window.rows) {
        if ((Get-PerformanceInteger $frame.epoch epoch) -ne $Spec.epoch) { throw 'Client epoch mismatch.' }
        foreach ($name in @('renderExtent', 'outputExtent', 'displayMillihz', 'qualityProfile')) {
            $metric = Get-PerformanceMetric $frame $name
            if (!$metric.Contains('value')) { $complete = $false; continue }
            $expected = switch ($name) {
                displayMillihz { 60000 }
                qualityProfile { $Spec.qualityProfile }
                default { ,$extent }
            }
            $actual = @($metric.value)
            if ($actual.Count -ne @($expected).Count) { throw "Invalid $name metric." }
            for ($index = 0; $index -lt $actual.Count; $index++) {
                if ((Get-PerformanceInteger $actual[$index] $name) -ne @($expected)[$index]) {
                    $Result.verdict = 'Fail'
                    $Result.reason = "Client $name differs from the frozen profile."
                    return
                }
            }
        }
        $present = Get-PerformanceMetric $frame presentIntervalNs
        if (!$present.Contains('value')) { $complete = $false; continue }
        $appInterval = Get-PerformanceMetric $frame appIntervalNs
        if ($appInterval.Contains('value') -and $appInterval.value -eq 0) { throw 'Application interval must be positive.' }
        $interval = Get-PerformanceInteger $present.value presentIntervalNs
        if ($interval -eq 0) { throw 'Presentation interval must be positive.' }
        $presentSum += $interval
        if ($interval * $fps -le 1000000000d) {
            $onTime++
            $cluster = $null
        } else {
            if (!$cluster) {
                $cluster = @{ firstFrame = $frame.frame; lastFrame = $frame.frame; worstNs = $interval }
                $misses.Add($cluster)
            }
            $cluster.lastFrame = $frame.frame
            $cluster.worstNs = [Math]::Max($cluster.worstNs, $interval)
        }
    }

    $Result.onTime = $onTime
    $Result.deadlineMissClusters = $misses
    foreach ($name in 'appIntervalNs', 'cpuTimeNs', 'presentIntervalNs') {
        if ($Result.metrics[$name].samples -ne $Window.rows.Count) { $complete = $false }
    }
    if (!$complete) {
        $Result.reason = 'Required frame measurements are unavailable.'
        return
    }
    if ($Result.metrics.inputToVisibleNs.samples -ne $Spec.inputSamples) {
        $Result.reason = 'Input-to-visible sample count differs from the frozen requirement.'
        return
    }
    $presentSpan = [decimal]$Window.rows[$Window.rows.Count - 1].elapsedNs - $Window.before.elapsedNs
    if ([decimal]::Abs($presentSum - $presentSpan) -gt (2 * $stallLimit)) {
        $Result.verdict = 'Fail'
        $Result.reason = 'Presentation timing does not cover the complete sample window.'
        return
    }
    $pass = 100 * $onTime -ge 99 * $Window.rows.Count -and
        $Result.metrics.presentIntervalNs.statisticsNs.worst -le $stallLimit -and
        $Result.metrics.inputToVisibleNs.statisticsNs.p95 -le $latencyLimit
    $Result.verdict = if ($pass) { 'Pass' } else { 'Fail' }
    $Result.reason = if ($pass) { 'Stage 1 client timing gates met.' } else { 'Presentation cadence, stall or input latency gate failed.' }
}

function Measure-PerformanceRole($Manifest, $Spec, [string]$Role, [scriptblock]$ReadLines) {
    $result = [ordered]@{ process = $Spec.process; verdict = 'Unavailable'; reason = '' }
    try {
        $capture = Read-PerformanceCapture (& $ReadLines $Spec.path) $Manifest $Spec $Role
        if ($Role -ceq 'authority') { $result.headroomTarget = 'Unavailable' }
        if (!$capture.finished) { $result.reason = 'Capture is missing its completion footer.'; return $result }
        $result.droppedRecords = $capture.droppedRecords
        $result.gaps = $capture.gaps
        if ($capture.droppedRecords) { $result.reason = 'Capture contains dropped records.'; return $result }
        $limit = if ($Role -ceq 'authority') { 16666667d } elseif ($Manifest.clientProfile -ceq 'target') { 50000000d } else { 100000000d }
        $kind = if ($Role -ceq 'authority') { 'tick' } else { 'frame' }
        $result.stallLedger = @(Get-PerformanceStalls $capture.samples $Spec.startNs $kind)
        $window = Get-PerformanceWindow $capture.samples $Spec.startNs $limit
        if (!$window) { $result.reason = 'The fixed 60-second window is not covered.'; return $result }
        $required = @('gatesFrozen', 'workloadVerified', 'artifactsMatched', 'functionalRecoveryPassed', 'timingIsolationVerified')
        if ($Role -ceq 'client') { $required += @('presentationVerified', 'inputToVisibleVerified') }
        $missing = @($required | Where-Object { $Manifest.evidence[$_] -isnot [bool] -or !$Manifest.evidence[$_] })
        if ($missing.Count) {
            $result.reason = "Independent prerequisite evidence missing: $($missing -join ', ')."
            return $result
        }
        if ($Role -ceq 'authority') { Test-AuthorityPerformance $window $result }
        else { Test-ClientPerformance $window $Manifest $Spec $result }
    } catch {
        $result.verdict = 'Fail'
        $result.reason = $_.Exception.Message
    }
    $result
}

function Measure-LivePerformance {
    param(
        [Parameter(Mandatory)][Collections.IDictionary]$Manifest,
        [scriptblock]$ReadLines = { param($Path) if ([IO.File]::Exists($Path)) { Get-Content -LiteralPath $Path -ErrorAction Stop } }
    )
    if ((Get-PerformanceInteger $Manifest.schemaVersion schemaVersion) -ne 1 -or $Manifest.scope -cne 'windows-live' -or
        $Manifest.clientProfile -cnotin @('minimum', 'target') -or $Manifest.clients.Count -ne 2 -or
        $Manifest.evidence -isnot [Collections.IDictionary]) { throw 'Invalid Stage 1 performance manifest.' }
    [void](Get-PerformanceInteger $Manifest.runId runId)
    [void](Get-PerformanceInteger $Manifest.sessionId sessionId)
    $processes = [Collections.Generic.HashSet[decimal]]::new()
    foreach ($spec in (@($Manifest.authority) + @($Manifest.clients))) {
        if ($spec.path -isnot [string] -or [string]::IsNullOrWhiteSpace($spec.path) -or
            !$processes.Add((Get-PerformanceInteger $spec.process process)) -or
            (Get-PerformanceInteger $spec.startNs startNs) -lt 15000000000d) {
            throw 'Invalid capture path, process identity or window start.'
        }
    }
    foreach ($client in $Manifest.clients) {
        if ((Get-PerformanceInteger $client.epoch epoch) -eq 0 -or
            (Get-PerformanceInteger $client.inputSamples inputSamples) -eq 0) {
            throw 'Client epoch and frozen input sample count must be positive.'
        }
        [void](Get-PerformanceInteger $client.qualityProfile qualityProfile)
    }
    $server = Measure-PerformanceRole $Manifest $Manifest.authority authority $ReadLines
    $clients = @($Manifest.clients | ForEach-Object { Measure-PerformanceRole $Manifest $_ client $ReadLines })
    $ordinary = if ($clients.verdict -contains 'Fail') { 'Fail' }
        elseif ($clients.verdict -contains 'Unavailable') { 'Unavailable' } else { 'Pass' }

    [ordered]@{
        schemaVersion = 1
        runId = $Manifest.runId
        sessionId = $Manifest.sessionId
        scope = $Manifest.scope
        clientProfile = $Manifest.clientProfile
        headlessServer = $server
        normalClient = @{ verdict = $ordinary; processes = $clients }
        crowdedClient = @{ verdict = 'Unavailable'; reason = 'Crowded yard workload is outside Stage 1.' }
        stretch = [ordered]@{
            'PERF-01' = @{ verdict = 'Unavailable'; reason = 'No 128-builder WAN yard workload.' }
            'PERF-02' = @{ verdict = 'Unavailable'; reason = 'No matching PERF-01 server workload.' }
            'PERF-03' = @{ verdict = 'Unavailable'; reason = 'No qualified 1440p/144 Hz normal-play workload.' }
            'PERF-04' = @{ verdict = 'Unavailable'; reason = 'No matching PERF-01 crowded client workload.' }
            'PERF-05' = @{ verdict = 'Unavailable'; reason = 'No matched core and addon scaling trials.' }
        }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if (!$ManifestPath) { throw 'Specify -ManifestPath.' }
        $manifest = Get-Content -LiteralPath $ManifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -AsHashtable -ErrorAction Stop
        $report = Measure-LivePerformance -Manifest $manifest
        $report | ConvertTo-Json -Depth 12
        if ($report.headlessServer.verdict -ne 'Pass' -or $report.normalClient.verdict -ne 'Pass') { exit 1 }
    } catch {
        Write-Error -ErrorAction Continue $_.Exception.Message
        exit 1
    }
}
