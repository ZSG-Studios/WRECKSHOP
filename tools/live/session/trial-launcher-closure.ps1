#Requires -Version 7.2

function Assert-LiveTrialLauncherCompanions {
    foreach ($name in 'Get-LiveManagedTrialNativeObservation','Get-LiveManagedTrialHostReceipt','Resolve-LiveTrialPublicFinish') {
        if (!(Get-Command -Name $name -CommandType Function -ErrorAction SilentlyContinue)) {
            throw "Selected trial awaits its reviewed public observer: $name"
        }
    }
}

function Resolve-LiveTrialLauncherClosure {
    param([Collections.IDictionary] $Context, [Collections.IDictionary] $RequiredFinal)

    $records = @($Context.children | ForEach-Object { $_.record })
    if ($Context.active.Count -or ($records.role -join '|') -cne 'Host|A|B' -or
        @($records | Where-Object {
            $_.role -isnot [string] -or $_.stop -isnot [string] -or $_.stop -cne 'Clean' -or
            $_.exit -isnot [int] -or $_.exit -ne 0 -or !$_.exitedAt
        }).Count) {
        throw 'Selected trial requires all three owned clean exits before causal finish readback.'
    }
    $hostRecord = $records[0]
    if ($hostRecord.authority -cne 'host.trace.jsonl.authority.jsonl') {
        throw 'Selected trial closed authority leaf differs from the registered Host.'
    }
    $path = Join-Path $Context.paths.logs 'host.trace.jsonl.authority.jsonl'
    $stream = [IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        $sha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream))
        $stream.Position = 0
        $reader = [IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$false,8192,$true)
        try {
            $rows = [Collections.Generic.List[object]]::new()
            $cursor = @{reader=$reader; pending=''; queued=[Collections.Generic.Queue[string]]::new()}
            while (Read-LiveLogLines $cursor) {
                while ($cursor.queued.Count) {
                    $line = $cursor.queued.Dequeue()
                    if (!$line) { throw 'Selected trial closed journal contains an empty row.' }
                    $rows.Add((ConvertFrom-Json -InputObject $line -AsHashtable))
                }
            }
            if ($cursor.pending.Length) { throw 'Selected trial closed journal ends in an incomplete row.' }
        } finally { $reader.Dispose() }
        $finishArgs = @{
            AuthorityRows=$rows.ToArray(); RunIdentity=$Context.identity; HostRecord=$hostRecord
            Mode=$Context.mode; RequiredFinal=$RequiredFinal; RequireClosed=$true
        }
        $finish = Resolve-LiveTrialPublicFinish @finishArgs
        if ((Get-FileHash -LiteralPath $path).Hash -cne $sha) { throw 'Selected trial closed authority capture changed during readback.' }
        [ordered]@{ Finish=$finish; AuthoritySha256=$sha; AuthorityLog=$hostRecord.authority }
    } finally { $stream.Dispose() }
}

function Resolve-LiveTrialLauncherBaselines {
    param([Collections.IDictionary] $Context)

    if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired' -or $Context.active.Count) {
        throw 'Selected baselines require a closed gameplay trial.'
    }
    $proof = [ordered]@{}
    foreach ($role in 'A','B') {
        $suffix = $role.ToLowerInvariant()
        $records = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ $role)
        $phases = @($Context.phases | Where-Object signal -CEQ "supplemental-$suffix-baseline")
        if ($records.Count -ne 1 -or $phases.Count -ne 1) {
            throw "Selected baseline requires one original role and phase for $role."
        }
        $record = $records[0]
        $phase = $phases[0]
        Assert-ObservationNumber $record.identity "$role baseline identity" 1
        Assert-ObservationNumber $record.attempt "$role baseline attempt" 1
        Assert-ObservationNumber $record.baselineEpoch "$role baseline epoch" 1
        Assert-ObservationNumber $phase.attempt "$role phase attempt" 1
        Assert-ObservationNumber $phase.process "$role phase process" 1
        Assert-ObservationNumber $phase.epoch "$role phase epoch" 1
        Assert-ObservationNumber $phase.tick "$role phase tick" 1
        Assert-ObservationNumber $phase.line "$role phase line" 1
        if ($record.attempt -ne 1 -or $record.log -cne "client-$suffix.log" -or
            $record.trace -cne "client-$suffix.trace.jsonl" -or $record.stop -cne 'Clean' -or
            $phase.role -cne $role -or $phase.attempt -ne $record.attempt -or $phase.process -ne $record.identity -or
            $phase.log -cne $record.log -or $phase.epoch -ne $record.baselineEpoch) {
            throw "Selected baseline registration differs for $role."
        }

        $headerRows = @(Read-ObservationJson @(Read-LiveClientCheckpointHeader $Context.paths.logs $record))
        if ($headerRows.Count -ne 1) { throw "Selected baseline needs one original capture header for $role." }
        $header = $headerRows[0]
        Assert-ObservationNumber $header.schemaVersion "$role capture schema" 1
        Assert-ObservationNumber $header.runId "$role capture run" 1
        Assert-ObservationNumber $header.sessionId "$role capture session" 1
        Assert-ObservationNumber $header.process "$role capture process" 1
        if ($header.kind -cne 'capture' -or $header.schemaVersion -ne 1 -or $header.role -cne 'client' -or
            $header.runId -ne $Context.identity -or $header.sessionId -ne $Context.identity -or
            $header.process -ne $record.identity) {
            throw "Selected baseline capture identity differs for $role."
        }

        $observed = (Read-ObservationClient @(Read-ObservationLog $Context.paths.logs $record.log)).baseline
        if ($observed.line -ne $phase.line -or $observed.tick -ne $phase.tick -or $observed.epoch -ne $phase.epoch) {
            throw "Selected baseline differs from the original stdout for $role."
        }
        $proof[$role] = [ordered]@{ Record=$record; Phase=$phase; Header=$header }
    }
    $proof
}
