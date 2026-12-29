#Requires -Version 7.2

function Convert-LiveRejoinProcessTime($Value) {
    if ($Value -is [datetime] -and $Value.Kind -eq [DateTimeKind]::Utc) { return $Value.Ticks }
    $time = [DateTime]::MinValue
    if ($Value -isnot [string] -or $Value -cnotmatch 'Z\z' -or
        ![DateTime]::TryParseExact($Value, 'o', [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::RoundtripKind, [ref]$time)) {
        throw 'Malformed rejoin process UTC timestamp'
    }
    $time.Ticks
}

function Read-LiveRejoinProcessWitness($Observer, $Reviewed, $Collection, $Original, $Replacement, $Frame) {
    if ($Reviewed.ObserverSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Collection.ObserverSha256 -cne $Reviewed.ObserverSha256) { throw 'Rejoin process witness digest mismatch' }
    if (!(Test-LiveReplacementNumber $Observer.SchemaVersion) -or $Observer.SchemaVersion -ne 1 -or $Observer.RunId -cne $Reviewed.RunId -or
        !(Test-LiveReplacementNumber $Observer.SessionId) -or $Observer.SessionId -ne $Reviewed.SessionId -or $Observer.ProofId -cne $Reviewed.ProofId -or
        !(Test-LiveReplacementNumber $Observer.HostProcess) -or $Observer.HostProcess -ne $Collection.HostProcess -or $Observer.Clock -cne 'launcher-stopwatch' -or
        !(Test-LiveReplacementNumber $Observer.TicksPerSecond)) { throw 'Rejoin process witness origin mismatch' }
    foreach ($pair in @(@($Observer.Original,$Original), @($Observer.Replacement,$Replacement))) {
        $sample, $role = $pair
        if (!$sample -or $sample.Role -cne $role.Name -or $sample.Attempt -ne $role.Attempt -or
            !(Test-LiveReplacementNumber $sample.Process) -or $sample.Process -ne $role.Record.identity -or
            !(Test-LiveReplacementNumber $sample.Pid) -or $sample.Pid -ne $role.Record.pid -or
            (Convert-LiveRejoinProcessTime $sample.StartedAt) -ne $role.Start) {
            throw 'Rejoin process witness instance mismatch'
        }
    }

    $crash = $Reviewed.ProofId -ceq 'crash-rejoin-inside-timeout'
    $expected = if ($crash) { @('OriginalExited','ReplacementStarting','FrameJoined') } else { @('FrameJoined','OriginalLive') }
    $rows = @($Observer.Rows)
    if ($rows.Count -lt $expected.Count) {
        return @{ Status='unavailable'; Reason='Missing rejoin process witness sample' }
    }
    if ($rows.Count -ne $expected.Count) { throw 'Unexpected rejoin process witness sample count' }
    $previous = 0
    $references = [ordered]@{}
    for ($i = 0; $i -lt $expected.Count; $i++) {
        $row = $rows[$i]
        $kind = $expected[$i]
        if (!(Test-LiveReplacementNumber $row.Order) -or $row.Order -ne $i + 1 -or $row.Kind -cne $kind -or
            !(Test-LiveReplacementNumber $row.At) -or $row.At -le $previous) {
            throw 'Rejoin process witness order mismatch'
        }
        $previous = $row.At
        $process = if ($kind -ceq 'FrameJoined') { $Replacement.Record.identity } else { $Original.Record.identity }
        if (!(Test-LiveReplacementNumber $row.Process) -or $row.Process -ne $process) {
            throw 'Rejoin process witness sample process mismatch'
        }
        if ($kind -cin @('OriginalExited','OriginalLive')) {
            if ($null -eq $row.HasExited) {
                return @{ Status='unavailable'; Reason='Missing original process state sample' }
            }
            if ($row.HasExited -isnot [bool] -or $row.HasExited -ne $crash) {
                throw 'Original process witness state mismatch'
            }
        }
        if ($kind -ceq 'FrameJoined') {
            foreach ($field in 'EvidenceId','Epoch','BaselineTick','Tick','Frame','BaselineLine','ExtractionLine','ReadbackLine') {
                if ($null -eq $row[$field]) { return @{ Status='unavailable'; Reason="Missing frame witness $field" } }
                if ($row[$field] -cne $Frame[$field] -or
                    ($field -cne 'EvidenceId' -and !(Test-LiveReplacementNumber $row[$field]))) {
                    throw "Rejoin frame witness mismatch: $field"
                }
            }
        }
        $references[$kind] = $row.Order
    }
    [ordered]@{ Status='proved'; Orders=$references }
}

function Get-LiveRejoinLifecycleEvidence($Launcher, $Collection, $Reviewed, $Original, $Replacement, $ProcessEvidence) {
    # The caller verifies closed bytes and binds the supplied source names and digests.
    $proof = $Reviewed.ProofId
    if ($proof -cnotin @('concurrent-same-player','crash-rejoin-inside-timeout') -or
        $Launcher.schemaVersion -ne 1 -or $Launcher.mode -cne 'RejoinVariant' -or $Launcher.variant -cne $proof -or
        $Collection.SchemaVersion -ne 1 -or $Collection.ProofId -cne $proof -or
        $Collection.CollectionComplete -isnot [bool] -or !$Collection.CollectionComplete -or
        !$Reviewed.RunId -or $Launcher.runId -cne $Reviewed.RunId -or $Collection.RunId -cne $Reviewed.RunId -or
        !(Test-LiveReplacementNumber $Reviewed.SessionId) -or $Launcher.sessionId -ne $Reviewed.SessionId -or
        !(Test-LiveReplacementNumber $Reviewed.AnchorTick) -or $Launcher.anchorTick -ne $Reviewed.AnchorTick -or
        $Collection.AnchorTick -ne $Reviewed.AnchorTick -or !(Test-LiveReplacementNumber $Collection.HostProcess) -or
        $Collection.HostProcess -ne $Launcher.roleIdentities.Host) { throw 'Lifecycle does not match the selected closed rejoin run' }
    foreach ($pin in 'SourceSha256','PinsSha256','MaterializedPlanSha256','VariantRegistrySha256','VariantCollectionSha256') {
        $launcherKey = $pin.Substring(0,1).ToLowerInvariant() + $pin.Substring(1)
        if ($Reviewed[$pin] -cnotmatch '\A[0-9A-F]{64}\z' -or $Launcher[$launcherKey] -cne $Reviewed[$pin]) {
            throw "Rejoin lifecycle pin mismatch: $pin"
        }
    }
    if ($Collection.MaterializedPlanSha256 -cne $Reviewed.MaterializedPlanSha256 -or
        $Collection.RegistrySha256 -cne $Reviewed.VariantRegistrySha256) { throw 'Rejoin lifecycle plan or registry mismatch' }
    foreach ($image in 'client','server','worker','module') {
        if ($Reviewed.Artifacts[$image] -cnotmatch '\A[0-9A-F]{64}\z' -or
            $Launcher.artifacts[$image] -cne $Reviewed.Artifacts[$image]) { throw "Rejoin lifecycle image mismatch: $image" }
    }

    $roles = @(
        @{ Name='B'; EventRole='BOriginal'; Attempt=1; Capture=$Original; Prefix='Original' }
        @{ Name='BClean'; EventRole='BReplacement'; Attempt=2; Capture=$Replacement; Prefix='Replacement' }
    )
    $order = 0
    foreach ($event in $Collection.Events) {
        $order++
        if (!(Test-LiveReplacementNumber $event.Order) -or $event.Order -ne $order) {
            throw 'Missing or unordered rejoin collection event ordinal'
        }
    }
    foreach ($role in $roles) {
        $records = @($Launcher.processes | Where-Object { $_.role -ceq $role.Name })
        if (!$records.Count) { return @{ Status='unavailable'; Reason="Missing $($role.Name) process" } }
        if ($records.Count -ne 1) { throw "Ambiguous $($role.Name) process" }
        $record = $records[0]
        $role.Record = $record
        if ($record.attempt -ne $role.Attempt -or !(Test-LiveReplacementNumber $record.identity) -or
            !(Test-LiveReplacementNumber $record.pid) -or $record.identity -ne $Launcher.roleIdentities[$role.Name] -or
            $record.identity -eq $Collection.HostProcess -or
            $record.identity -ne $Collection.Lifecycle[($role.Prefix + 'Process')]) { throw 'Rejoin process identity mismatch' }
        foreach ($kind in 'Log','Trace') {
            $name = $kind + 'Name'
            $digest = $kind + 'Sha256'
            $pin = $Reviewed[($role.Prefix + $digest)]
            if (!$record[$kind.ToLowerInvariant()] -or $role.Capture[$name] -cne $record[$kind.ToLowerInvariant()] -or
                $pin -cnotmatch '\A[0-9A-F]{64}\z' -or $role.Capture[$digest] -cne $pin) {
                throw "Rejoin $($role.Name) $kind source pin mismatch"
            }
        }
        if (!$role.Capture.Header -or !$role.Capture.Lines.Count) {
            return @{ Status='unavailable'; Reason="Missing $($role.Name) client source" }
        }
        $header = ConvertFrom-LiveReplacementJson $role.Capture.Header
        Assert-LiveReplacementHeader $header 'capture' $Reviewed.SessionId $record.identity
        if ($header.role -cne 'client') { throw 'Rejoin capture is not a client source' }

        foreach ($kind in 'Started','Exited','Presented') {
            $events = @($Collection.Events | Where-Object { $_.Role -ceq $role.EventRole -and $_.Kind -ceq $kind })
            if ($events.Count -gt 1) { throw "Repeated $($role.EventRole) $kind event" }
            if (!$events.Count) { continue }
            if ($events[0].Process -ne $record.identity -or $events[0].Attempt -ne $role.Attempt) {
                throw 'Rejoin lifecycle event identity mismatch'
            }
            $role[$kind] = $events[0]
        }
        if (!$role.Started -or !$role.Exited -or !$record.startedAt -or !$record.exitedAt -or $null -eq $record.exit) {
            return @{ Status='unavailable'; Reason="Missing $($role.Name) native lifetime or collection event" }
        }
        $role.Start = Convert-LiveRejoinProcessTime $record.startedAt
        $role.End = Convert-LiveRejoinProcessTime $record.exitedAt
        if ($role.Exited.Order -le $role.Started.Order -or
            $role.Started.Pid -ne $record.pid -or $role.Started.EvidenceId -cne 'process-start' -or
            $role.Exited.EvidenceId -cne 'process-exit' -or $role.Exited.ExitCode -ne $record.exit -or
            (Convert-LiveRejoinProcessTime $role.Started.StartedAt) -ne $role.Start -or
            (Convert-LiveRejoinProcessTime $role.Exited.ExitedAt) -ne $role.End -or
            $Collection.Lifecycle[($role.Prefix + 'StartOrder')] -ne $role.Started.Order) {
            throw 'Rejoin native lifetime and collection disagree'
        }
    }

    $old, $new = $roles
    if ($old.Record.identity -eq $new.Record.identity -or $old.Record.log -ceq $new.Record.log -or
        $old.Record.trace -ceq $new.Record.trace -or $old.Started.Order -ge $new.Started.Order -or
        $Collection.Lifecycle.OriginalExitOrder -ne $old.Exited.Order -or
        $Collection.Lifecycle.OriginalExitKind -cne $old.Exited.ExitKind) { throw 'Rejoin process pair or original exit mismatch' }
    if (!$new.Presented -or !$old.Record.baselineEpoch -or !$new.Record.baselineEpoch -or
        !($old.Capture.Lines -clike 'client_observation *baseline=true') -or
        !($old.Capture.Lines -clike 'client_view phase=movement *')) {
        return @{ Status='unavailable'; Reason='Missing client baseline, movement view or collection presentation' }
    }
    $originalClient = Read-ObservationClient $old.Capture.Lines
    $frame = Read-LiveReplacementFrame $new.Capture.Lines @{
        OriginalEpoch=$originalClient.baseline.epoch; ReplacementProcess=$new.Record.identity; ReplacementAttempt=2
    }
    if (!$frame) { return @{ Status='unavailable'; Reason='Missing replacement movement framebuffer readback' } }
    if ($originalClient.baseline.epoch -ne $old.Record.baselineEpoch -or $frame.Epoch -ne $new.Record.baselineEpoch -or
        $frame.BaselineTick -lt $Reviewed.AnchorTick + 94 -or $frame.BaselineTick -gt $Reviewed.AnchorTick + 210 -or
        $new.Presented.EvidenceId -cne $frame.EvidenceId -or
        $new.Presented.Order -le $new.Started.Order -or $new.Presented.Order -ge $new.Exited.Order -or
        $Collection.Lifecycle.ReplacementAttemptOrder -ne $new.Presented.Order -or
        $new.Presented.OriginalWasLive -isnot [bool]) { throw 'Independent replacement frame and collection disagree' }

    if (!$ProcessEvidence -or !$Collection.ObserverSha256) {
        return @{ Status='unavailable'; Reason='Missing pinned rejoin process witness' }
    }
    if ($proof -ceq 'crash-rejoin-inside-timeout') {
        if ($old.Exited.ExitKind -cne 'Crash' -or $old.Record.stopDiagnostics.verdict -cne 'crash-exit' -or
            $old.Exited.Order -ge $new.Started.Order -or $new.Presented.OriginalWasLive) {
            throw 'Rejoin collection does not match the original crash'
        }
        $relationship = 'crash-before-replacement-start'
    } else {
        if (!$new.Presented.OriginalWasLive -or $new.Presented.Order -ge $old.Exited.Order) {
            throw 'Rejoin collection does not match concurrent presentation'
        }
        if ($old.Record.pid -eq $new.Record.pid) { throw 'Concurrent clients share an OS process identifier' }
        $relationship = 'original-live-after-replacement-frame'
    }

    $witness = Read-LiveRejoinProcessWitness $ProcessEvidence $Reviewed $Collection $old $new $frame
    if ($witness.Status -cne 'proved') { return $witness }
    $refs = [ordered]@{
        ObserverSha256=$Reviewed.ObserverSha256; ObserverClock=$ProcessEvidence.Clock; ObserverRows=$witness.Orders
        OriginalStartedOrder=$old.Started.Order; OriginalExitedOrder=$old.Exited.Order
        ReplacementStartedOrder=$new.Started.Order; ReplacementPresentedOrder=$new.Presented.Order
        ReplacementExitedOrder=$new.Exited.Order; OriginalBaselineLine=$originalClient.baseline.line
        ReplacementBaselineLine=$frame.BaselineLine; ExtractionLine=$frame.ExtractionLine; ReadbackLine=$frame.ReadbackLine
        OriginalLogSha256=$old.Capture.LogSha256; OriginalTraceSha256=$old.Capture.TraceSha256
        ReplacementLogSha256=$new.Capture.LogSha256; ReplacementTraceSha256=$new.Capture.TraceSha256
    }

    [ordered]@{
        Status='proved'; Relationship=$relationship; ProofId=$proof; RunId=$Reviewed.RunId
        Lifecycle=$Collection.Lifecycle; Presentation=$frame
        OriginalBaselineLine=$originalClient.baseline.line; BaselineLine=$frame.BaselineLine; SourceRefs=$refs
        Original=@{ Log=$old.Capture.LogName; Trace=$old.Capture.TraceName; Pid=$old.Record.pid
            StartedAt=$old.Record.startedAt; ExitedAt=$old.Record.exitedAt
            LogSha256=$old.Capture.LogSha256; TraceSha256=$old.Capture.TraceSha256 }
        Replacement=@{ Log=$new.Capture.LogName; Trace=$new.Capture.TraceName; Pid=$new.Record.pid
            StartedAt=$new.Record.startedAt; ExitedAt=$new.Record.exitedAt
            LogSha256=$new.Capture.LogSha256; TraceSha256=$new.Capture.TraceSha256 }
    }
}
