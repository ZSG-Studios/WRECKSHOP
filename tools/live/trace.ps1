#Requires -Version 7.2
. "$PSScriptRoot/observations.ps1"

function Read-ObservationLog([string] $Directory, [string] $Name) {
    if ($Name -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,127}\z' -or $Name.EndsWith('.')) {
        throw 'Expected an observation log basename'
    }
    $path = Join-Path $Directory $Name
    $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
    if ($item.PSIsContainer -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected an ordinary observation log'
    }
    $stream = [IO.File]::Open($path, 'Open', 'Read', 'Read')
    try {
        if (!$stream.Length -or $stream.Length -gt 67108864) { throw 'Invalid observation log length' }
        [void]$stream.Seek(-1, 'End')
        if ($stream.ReadByte() -ne 10) { throw 'Incomplete observation log line' }
        $stream.Position = 0
        $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false,$true))
        try {
            while ($null -ne ($line = $reader.ReadLine())) {
                if ($line.Length -gt 65536) { throw 'Oversized observation line' }
                $line
            }
        } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
}

function Read-ObservationJson([string[]] $Lines) {
    foreach ($line in $Lines) {
        try { $row = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 16 -ErrorAction Stop }
        catch { throw 'Invalid producer JSON line' }
        if ($row -isnot [System.Collections.IDictionary]) { throw 'Expected an observation object' }
        $row
    }
}

function Assert-ObservationSequence([object[]] $Rows, $Attempted, $Written, $Drops) {
    foreach ($value in $Attempted,$Written,$Drops) {
        Assert-ObservationNumber $value 'producer accounting'
    }
    if ($Attempted -ne $Rows.Count -or $Written -ne $Rows.Count -or $Drops -ne 0) {
        throw 'Incomplete producer accounting'
    }
    for ($index = 0; $index -lt $Rows.Count; $index++) {
        Assert-ObservationNumber $Rows[$index].sequence 'producer sequence' 1
        if ($Rows[$index].sequence -ne $index + 1) { throw 'Missing or repeated producer sequence' }
    }
}

function Read-ObservationClient([string[]] $Lines) {
    $snapshots = @{}
    $cues = [Collections.Generic.List[object]]::new()
    $baseline = $null
    $view = $null
    $previousTick = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i]
        if ($line.StartsWith('client_observation ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=([0-9]+) position_mm=\[(-?[0-9]+), (-?[0-9]+), (-?[0-9]+)\] owner=(?:None|Some\(([0-9]+)\)) revision=([0-9]+) contacts=([0-9]+) baseline=(true|false)\z') {
                throw 'Malformed client snapshot'
            }
            $row = @{
                epoch=[long]$Matches[1]; tick=[long]$Matches[2]; bodyId=$Matches[3]
                positionMm=@([int]$Matches[4],[int]$Matches[5],[int]$Matches[6]); owner=$Matches[7]
                revision=[long]$Matches[8]; contacts=[long]$Matches[9]; baseline=$Matches[10] -ceq 'true'; line=$i+1
            }
            if (!$baseline) {
                if (!$row.baseline -or $row.epoch -lt 1) { throw 'Missing first client baseline' }
                $baseline = $row
            } elseif ($row.epoch -ne $baseline.epoch -or $row.baseline) { throw 'Unexpected client baseline or epoch change' }
            if ($row.tick -le $previousTick) { throw 'Repeated or unordered client observation' }
            $snapshots[[string]$row.tick] = $row
            $previousTick = $row.tick
        } elseif ($line.StartsWith('client_view ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_view phase=movement local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=([0-9]+)\z' -or $view) {
                throw 'Malformed or duplicate client movement view'
            }
            $view = @{ epoch=[long]$Matches[1]; tick=[long]$Matches[2]; bodyId=$Matches[3] }
        } elseif ($line.StartsWith('client_cue ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_cue local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) id=([0-9]+)\z' -or
                !$baseline -or [long]$Matches[1] -ne $baseline.epoch -or [long]$Matches[2] -gt $previousTick) {
                throw 'Malformed or uncorrelated client cue'
            }
            $cues.Add(@{ tick=[long]$Matches[2]; id=$Matches[3]; deliveredThrough=$previousTick })
        }
    }
    if (!$baseline) { throw 'Missing client snapshots' }
    $shown = if ($view) { $snapshots[[string]$view.tick] }
    if (!$shown -or $view.epoch -ne $baseline.epoch -or $shown.bodyId -cne $view.bodyId) {
        throw 'Missing client movement view or matching confirmed snapshot'
    }
    @{ snapshots=$snapshots; cues=$cues; baseline=$baseline; cueOffset=0; view=$view }
}

function Get-ObservationOwner($Raw, $Actors) {
    if ($null -eq $Raw -or $Raw -ceq '') { return 'none' }
    $key = [string]$Raw
    if (!$Actors.ContainsKey($key)) { throw 'Owner has no observed actor binding' }
    $Actors[$key]
}

function Test-ObservedWorkerCommit($Event, $Row, $Lane) {
    $commit = $Lane[[string]$Event.tick]
    $Row.outcome -ceq 'reply' -and $Event.outcome -ceq 'reply' -and
        [string]$Event.returnedRequestId -ceq $Row.requestId -and $Event.returnedIncarnation -eq $Row.incarnation -and
        $commit -and [string]$commit.requestId -ceq $Row.requestId -and
        $null -ne $commit.beforeXMm -and $null -ne $commit.afterXMm -and $commit.beforeXMm -ne $commit.afterXMm
}

function Test-LiveNativeSnapshot($Before, $After) {
    $Before -and $After -and $Before.positionMm.Count -eq 3 -and $After.positionMm.Count -eq 3 -and
        [string]$Before.bodyId -ceq [string]$After.bodyId -and
        ($Before.positionMm -join '|') -ceq ($After.positionMm -join '|') -and
        [string]$Before.owner -ceq [string]$After.owner -and $Before.contacts -eq $After.contacts -and
        $Before.revision -eq $After.revision
}

function Join-LiveNativeControlObservation($Launcher, $Plan, $HostRecord, $Expected, $Ticks, $Lane, $Clients,
    $Recipients, $Publications, $HostCues, $HostWorker, [string[]] $Lines) {
    $scopes = @{
        'addon-disabled'='nativeHostOperation'; 'movement-denied'='nativeHostOperation'
        'position-hidden'='nativeHostOperation'; 'contact-hidden'='nativeHostOperation'; 'grants-restored'='nativeHostOperation'
        'expired-generation'='armedHostValidatorFixture'; 'bad-second-command'='armedHostValidatorFixture'
        'bad-worker-reply'='armedHostValidatorFixture'; 'worker-interrupted'='armedOwnedWorkerLoss'
        'fresh-worker-control'='recoveryReady'
    }
    $steps = @($Plan.Steps | Where-Object Action -CEQ 'Control')
    $controls = @{}
    $ordinal = 0
    foreach ($step in $steps) {
        $ordinal++
        $name = $step.Control
        $entries = @($Launcher.controls | Where-Object name -CEQ $name)
        if ($name -cnotin $scopes.Keys -or $entries.Count -ne 1 -or $controls.ContainsKey($name)) {
            throw 'Missing, duplicate or unrelated planned native control receipt'
        }
        $entry = $entries[0]
        $path = "connection-evidence/control-$ordinal.json"
        $nativeId = "host-control-$($HostRecord.pid)-$ordinal-$($entry.tick)"
        if ($entry.scope -cne $scopes[$name] -or $entry.receiptPath -cne $path -or
            $entry.receiptSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $entry.evidenceId -cne "$path@$($entry.receiptSha256)" -or
            $entry.nativeEvidenceId -cne $nativeId -or
            $entry.role -cne 'Host' -or $entry.attempt -ne $HostRecord.attempt -or $entry.process -ne $HostRecord.identity -or
            $entry.serverPid -ne $HostRecord.pid -or $entry.requestOrdinal -ne $ordinal -or $entry.beforeTick -ne $step.BeforeTick -or
            !$Ticks.ContainsKey($name) -or $entry.notBeforeTick -le 0 -or $entry.tick -lt $entry.notBeforeTick -or
            $entry.tick -ge $entry.beforeTick -or $entry.beforeTick -gt $Ticks[$name]) {
            throw "Bound native control receipt differs for $name"
        }
        $controls[$name] = $entry
    }
    if (@($Launcher.controls).Count -ne $controls.Count) { throw 'Unrelated native control receipt' }

    $observations = @{}
    $identities = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        if (!$line.StartsWith('host_validator_fixture ', [StringComparison]::Ordinal)) { continue }
        if ($line -cmatch '\Ahost_validator_fixture control=(expired-generation) tick=([1-9][0-9]*) target=([1-9][0-9]*) sequence=([1-9][0-9]*) refusal=Some\(Stale\)\z') {
            $event = @{control=$Matches[1]; tick=[long]$Matches[2]; targetTick=[long]$Matches[3]; inputSequence=[long]$Matches[4]; refusal='Stale'}
            $key = "$($event.control)/$($event.inputSequence)"
        } elseif ($line -cmatch '\Ahost_validator_fixture control=(bad-second-command|bad-worker-reply) tick=([1-9][0-9]*) request=([1-9][0-9]*) refusal=Reply unchanged=true\z') {
            $event = @{control=$Matches[1]; tick=[long]$Matches[2]; requestId=[long]$Matches[3]; refusal='Reply'}
            $key = "worker/$($event.requestId)"
        } else {
            throw 'Malformed or unconfirmed host validator fixture rejection'
        }
        $name = $event.control
        $entry = $controls[$name]
        if (!$entry -or !$identities.Add($key) -or $event.tick -lt $entry.tick -or $event.tick -gt $Ticks[$name] -or
            ($event.targetTick -and ($event.targetTick -lt $entry.notBeforeTick -or $event.targetTick -gt $Ticks[$name]))) {
            throw 'Duplicate or out-of-window host validator fixture outcome'
        }
        if ($event.requestId) {
            $exchange = $HostWorker["$($entry.workerIncarnation)/$($event.requestId)"]
            if (!$exchange -or $exchange.tick -ne $event.tick -or $exchange.outcome -cne 'reply' -or
                $exchange.returnedRequestId -ne $event.requestId -or $exchange.returnedIncarnation -ne $exchange.incarnation) {
                throw 'Host validator copy lacks its ordinary worker exchange counterpart'
            }
            $event.workerExchangeSequence = $exchange.sequence
        }
        $event.line = $index + 1
        if (!$observations.ContainsKey($name)) { $observations[$name] = [Collections.Generic.List[object]]::new() }
        $observations[$name].Add($event)
    }

    $previous = $null
    foreach ($sample in $Expected.Samples) {
        $name = $sample.Id
        if ($controls[$name].scope -ceq 'armedHostValidatorFixture') {
            if (!$previous -or !$observations.ContainsKey($name)) { throw "Missing actual host validator fixture outcome for $name" }
            $start = $Ticks[$previous.Id]
            $end = $Ticks[$name]
            $baseline = $Lane[[string]$start].snapshot
            foreach ($event in $observations[$name]) {
                if ($event.tick -le $start -or ($event.targetTick -and $event.targetTick -le $start)) {
                    throw "Host validator fixture precedes its observed baseline for $name"
                }
            }
            for ($tick = $start + 1; $tick -le $end; $tick++) {
                $commit = $Lane[[string]$tick]
                if (!(Test-LiveNativeSnapshot $baseline $commit.snapshot) -or $null -eq $commit.beforeXMm -or
                    $null -eq $commit.afterXMm -or $commit.beforeXMm -ne $commit.afterXMm) {
                    throw "Authority changed during host validator fixture $name"
                }
            }
            if (@($HostCues | Where-Object { $_.tick -gt $start -and $_.tick -le $end }).Count) {
                throw "Authority emitted a cue during host validator fixture $name"
            }
            if (!$sample.To) { throw "Host validator fixture lacks frozen recipients for $name" }
            foreach ($recipient in $sample.To) {
                $client = $Clients[$Recipients[$recipient]]
                $peer = $client.binding.peer
                $epoch = $client.binding.epoch
                foreach ($tick in $start,$end) {
                    if (!(Test-LiveNativeSnapshot $baseline $client.snapshots[[string]$tick]) -or
                        !(Test-LiveNativeSnapshot $baseline $Publications["$peer/$epoch/$tick"])) {
                        throw "Recipient disagrees with unchanged host validator state for $name"
                    }
                }
                if (@($client.cues | Where-Object { $_.tick -gt $start -and $_.tick -le $end }).Count) {
                    throw "Recipient observed a cue during host validator fixture $name"
                }
            }
        }
        $previous = $sample
    }
    foreach ($step in $steps) {
        $entry = $controls[$step.Control]
        [ordered]@{
            control=$entry.name; scope=$entry.scope; receiptSha256=$entry.receiptSha256
            hostProcess=$HostRecord.identity; receiptOrdinal=$entry.requestOrdinal; armedTick=$entry.tick
            observations=@(if ($observations.ContainsKey($entry.name)) { $observations[$entry.name].ToArray() })
        }
    }
}

function ConvertFrom-LiveTrace {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Launcher,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Receipt,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Plan,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Expected,
        [Parameter(Mandatory)][string] $LogDirectory,
        [System.Collections.IDictionary] $InterruptionReceipt,
        [System.Collections.IDictionary] $PeerExpiryReceipt
    )
    if ($Launcher.schemaVersion -ne 1 -or $Launcher.scope -cne 'windows-live' -or
        $Launcher.subject -cne 'experiences/movement/multiplayer' -or $Receipt.subject -cne $Launcher.subject -or
        $Receipt.run -cne $Launcher.runId -or $Receipt.evidenceLayer -cne 'launcher-collection' -or
        $Receipt.launcher -cne 'launcher.json' -or $Receipt.result -cne 'pass' -or
        $null -eq $Receipt.exitCode -or $Receipt.exitCode -ne 0 -or $Plan.AnchorTick -ne $Launcher.anchorTick) {
        throw 'Missing matching completed launcher collection or scenario anchor'
    }
    Assert-ObservationId $Launcher.runId 'launcher run'
    Assert-ObservationNumber $Launcher.sessionId 'launcher session' 1
    Assert-ObservationNumber $Launcher.anchorTick 'scenario anchor' 1
    $roleByRecipient = @{ 'A:1'='A'; 'B:1'='B'; 'B:2'='BClean'; 'B:3'='BCrash' }
    $attemptByRole = @{ Host=1; A=1; B=1; BClean=2; BCrash=3 }
    $records = @{}
    $processBirths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($record in $Launcher.processes) {
        if ($record.role -ceq 'Blank') { continue }
        if ($record.role -cnotin $attemptByRole.Keys -or $records.ContainsKey($record.role) -or
            $record.attempt -ne $attemptByRole[$record.role] -or $null -eq $record.exit) {
            throw 'Invalid or duplicate launcher role attempt'
        }
        $isCrash = $record.role -ceq 'BClean'
        if (($isCrash -and $record.stop -cne 'Crash') -or
            (!$isCrash -and ($record.stop -cne 'Clean' -or $record.exit -ne 0))) {
            throw 'Incomplete launcher role stop evidence'
        }
        Assert-ObservationNumber $record.identity 'launcher process identity' 1
        Assert-ObservationNumber $record.pid 'launcher process PID' 1
        $started = [DateTimeOffset]::MinValue
        if (![DateTimeOffset]::TryParse([string]$record.startedAt, [ref]$started) -or
            !$processBirths.Add("$($record.pid)/$($started.UtcDateTime.Ticks)")) {
            throw 'Missing or duplicate launcher process birth identity'
        }
        $records[$record.role] = $record
    }
    if ($records.Count -ne $attemptByRole.Count) { throw 'Missing launcher role attempts' }
    $manifest = [ordered]@{
        schemaVersion=1; scope=$Launcher.scope; runId=$Launcher.runId; sessionId=[string]$Launcher.sessionId
        bodyId=$null; processes=@{ authority=[string]$records.Host.identity }; workers=@{}
    }
    $hostLog = @(Read-ObservationJson @(Read-ObservationLog $LogDirectory "$($records.Host.trace).authority.jsonl"))
    if ($hostLog.Count -lt 3 -or $hostLog[0].kind -cne 'authorityCapture' -or $hostLog[0].schemaVersion -ne 1 -or
        $hostLog[0].runId -ne $Launcher.sessionId -or $hostLog[0].sessionId -ne $Launcher.sessionId -or
        $hostLog[0].process -ne $records.Host.identity) { throw 'Authority trace identity mismatch' }
    $footer = $hostLog[-1]
    if ($footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.incompleteTicks -ne 0 -or $footer.workerTelemetryDrops -ne 0) { throw 'Missing complete authority footer' }
    $hostRows = @($hostLog[1..($hostLog.Count-2)])
    Assert-ObservationSequence $hostRows $footer.attempted $footer.written $footer.droppedRecords
    $hostTiming = @(Read-ObservationLog $LogDirectory $records.Host.trace)
    $timingHeader = @(Read-ObservationJson @($hostTiming[0]))
    if ($timingHeader[0].kind -cne 'capture' -or $timingHeader[0].role -cne 'authority' -or
        $timingHeader[0].schemaVersion -ne 1 -or $timingHeader[0].process -ne $records.Host.identity -or
        $timingHeader[0].runId -ne $Launcher.sessionId -or $timingHeader[0].sessionId -ne $Launcher.sessionId) {
        throw 'Authority checkpoint trace identity mismatch'
    }
    $commits = @{}
    $admissions = @{}
    $publications = @{}
    $hostWorker = @{}
    $workerReady = @{}
    $workerLost = @{}
    $workerShutdown = @{}
    $qualifications = [Collections.Generic.List[object]]::new()
    $lane = @{}
    $hostStop = $null
    $hostCues = [Collections.Generic.List[object]]::new()
    $lastCommit = 0
    foreach ($row in $hostRows) {
        switch -CaseSensitive ($row.kind) {
            laneCommit {
                Assert-ObservationNumber $row.tick 'committed tick' 1
                if ($row.tick -ne $lastCommit + 1 -or $row.snapshotStatus -cne 'observed' -or !$row.snapshot) {
                    throw 'Missing consecutive authority commit or canonical snapshot'
                }
                $commits[[string]$row.tick] = $row.snapshot
                $lane[[string]$row.tick] = $row
                $lastCommit = $row.tick
            }
            admittedPeer {
                foreach ($f in 'peer','epoch','player') { Assert-ObservationNumber $row[$f] "admitted $f" 1 }
                $epoch = [string]$row.epoch
                if (!$admissions.ContainsKey($epoch)) { $admissions[$epoch] = [Collections.Generic.List[object]]::new() }
                $admissions[$epoch].Add($row)
            }
            committedCue {
                Assert-ObservationNumber $row.tick 'committed cue tick' 1
                Assert-ObservationNumber $row.id 'committed cue ID' 1
                $hostCues.Add($row)
            }
            publishState {
                foreach ($f in 'peer','epoch','tick') { Assert-ObservationNumber $row[$f] "publication $f" 1 }
                $key = "$($row.peer)/$($row.epoch)/$($row.tick)"
                if ($publications.ContainsKey($key)) { throw 'Duplicate state publication' }
                $publications[$key] = $row.state
            }
            publishCue { }
            worker {
                foreach ($f in 'tick','requestTick','requestId','incarnation') { Assert-ObservationNumber $row[$f] "host worker $f" 1 }
                $key = "$($row.incarnation)/$($row.requestId)"
                if ($hostWorker.ContainsKey($key)) { throw 'Duplicate host worker link' }
                $hostWorker[$key] = $row
            }
            workerQualification { $qualifications.Add($row) }
            { $_ -cin 'workerReady','workerLost','workerShutdown' } {
                Assert-ObservationNumber $row.incarnation 'worker lifecycle incarnation' 1
                if ($row.kind -cne 'workerLost' -or $null -ne $row.workerPid) {
                    Assert-ObservationNumber $row.workerPid 'worker lifecycle PID' 1
                }
                $events = switch -CaseSensitive ($row.kind) {
                    workerReady { $workerReady }; workerLost { $workerLost }; workerShutdown { $workerShutdown }
                }
                $key = [string]$row.incarnation
                if ($events.ContainsKey($key)) { throw 'Duplicate worker lifecycle observation' }
                $events[$key] = $row
            }
            workerDisabled { throw 'Authority observed worker supervisor disabled' }
            hostStop {
                if ($hostStop) { throw 'Duplicate authority stop observation' }
                $hostStop = $row
            }
            default { throw 'Unknown authority observation kind' }
        }
    }
    if ($lastCommit -ne $footer.lastTick) { throw 'Authority final committed tick mismatch' }
    if ($hostRows[-1].kind -cne 'hostStop' -or $hostStop.tick -ne $lastCommit -or
        $null -eq $hostStop.debt -or $hostStop.debt -ne 0 -or
        $null -eq $hostStop.appExitCode -or $hostStop.appExitCode -ne 0) {
        throw 'Missing complete authority stop observation'
    }
    foreach ($field in 'sessionClosed','endpointStopped','workerAtAppExit','workerShutdown') {
        if ($hostStop[$field] -isnot [bool] -or !$hostStop[$field]) { throw 'Incomplete authority stop state' }
    }

    $actors = @{}
    $actorPlayers = @{}
    $clients = @{}
    foreach ($role in 'A','B','BClean','BCrash') {
        $record = $records[$role]
        $header = @(Read-ObservationLog $LogDirectory $record.trace | Select-Object -First 1)
        $identity = @(Read-ObservationJson $header)
        if ($identity.Count -ne 1 -or $identity[0].kind -cne 'capture' -or $identity[0].schemaVersion -ne 1 -or
            $identity[0].role -cne 'client' -or $identity[0].runId -ne $Launcher.sessionId -or
            $identity[0].sessionId -ne $Launcher.sessionId -or $identity[0].process -ne $record.identity) {
            throw 'Client capture identity mismatch'
        }
        $data = Read-ObservationClient @(Read-ObservationLog $LogDirectory $record.log)
        $rawEpoch = [string]$data.baseline.epoch
        $binding = @($admissions[$rawEpoch] | Where-Object { !$record.peer -or $_.peer -eq $record.peer })
        if ($binding.Count -ne 1) { throw 'Missing or ambiguous observed client admission' }
        $data.binding = $binding[0]
        $actor = if ($role -ceq 'A') { 'A' } else { 'B' }
        $player = [string]$data.binding.player
        if (($actors.ContainsKey($player) -and $actors[$player] -cne $actor) -or
            ($actorPlayers.ContainsKey($actor) -and $actorPlayers[$actor] -cne $player)) {
            throw 'Inconsistent stable actor binding'
        }
        $actors[$player] = $actor
        $actorPlayers[$actor] = $player
        if (@($clients.Values | Where-Object { $_.binding.epoch -eq $data.binding.epoch -and
            $_.binding.player -eq $data.binding.player }).Count) { throw 'Reused client admission epoch' }
        $manifest.processes[$role] = [string]$record.identity
        $data.projected = [Collections.Generic.List[object]]::new()
        $clients[$role] = $data
    }

    $phases = @{}
    foreach ($phase in $Launcher.phases) {
        if ($phases.ContainsKey($phase.signal)) { throw 'Duplicate launcher checkpoint' }
        $phases[$phase.signal] = $phase
    }
    $authority = [Collections.Generic.List[object]]::new()
    $lastTick = 0
    $cueTick = 0
    $checkpointTicks = @{}
    $lastCleanTick = 0
    foreach ($sample in $Expected.Samples) {
        $signal = $Plan.Signals[$sample.Id]
        $phase = $phases[$sample.Id]
        if (!$signal -or !$phase -or $phase.role -cne $signal.SourceRole -or !$records.ContainsKey($phase.role) -or
            $phase.process -ne $records[$phase.role].identity -or $phase.attempt -ne $records[$phase.role].attempt) {
            throw 'Missing or mismatched observed scenario checkpoint'
        }
        Assert-ObservationNumber $phase.tick 'checkpoint tick' 1
        Assert-ObservationNumber $phase.line 'checkpoint source line' 1
        $tick = $phase.tick
        if ($tick -le $lastTick -or !$commits.ContainsKey([string]$tick)) { throw 'Missing exact committed checkpoint' }
        $expectedLog = if ($phase.role -ceq 'Host') { $records.Host.trace } else { $records[$phase.role].log }
        if ($phase.log -cne $expectedLog) { throw 'Checkpoint cites the wrong producer log' }
        if ($signal.Kind -ceq 'FirstBaseline') {
            if ($phase.role -ceq 'Host' -or $phase.attempt -ne $signal.Attempt -or $tick -gt $signal.ByTick -or
                $clients[$phase.role].baseline.tick -ne $tick -or $phase.line -ne $clients[$phase.role].baseline.line) {
                throw 'Checkpoint does not select the observed first baseline'
            }
        } elseif ($signal.Kind -cnotin 'ConfirmedTick','ConfirmedTickAfterPeerExpiry' -or $tick -ne $signal.Tick) {
            throw 'Checkpoint differs from the planned exact tick'
        }
        if ($phase.role -ceq 'Host') {
            if ($phase.line -gt $hostTiming.Count) { throw 'Missing authority checkpoint source line' }
            $observedTick = @(Read-ObservationJson @($hostTiming[$phase.line-1]))
            if ($observedTick[0].kind -cne 'tick' -or $observedTick[0].tick -ne $tick) {
                throw 'Checkpoint does not match the authority source line'
            }
        } else {
            $chosen = $clients[$phase.role].snapshots[[string]$tick]
            if (!$chosen -or $phase.line -ne $chosen.line -or $phase.epoch -ne $chosen.epoch) {
                throw 'Checkpoint does not match the client source line'
            }
        }

        if ($signal.Kind -ceq 'ConfirmedTickAfterPeerExpiry') {
            $expiry = $signal.RequiresPeerExpiry
            $old = $clients.BClean.binding
            if (!$PeerExpiryReceipt -or $phase.role -cne 'Host' -or $expiry.Player -cne 'B' -or
                $expiry.Attempt -ne 2 -or $expiry.ProcessRole -cne 'BClean' -or !$lastCleanTick -or
                $PeerExpiryReceipt.schemaVersion -ne 1 -or $PeerExpiryReceipt.kind -cne 'peer-expired' -or
                $PeerExpiryReceipt.reason -cne 'timeout' -or $PeerExpiryReceipt.runId -cne $Launcher.runId -or
                $PeerExpiryReceipt.sessionId -ne $Launcher.sessionId -or $PeerExpiryReceipt.authorityProcess -ne $records.Host.identity -or
                $PeerExpiryReceipt.clientProcess -ne $records.BClean.identity -or
                $PeerExpiryReceipt.peer -ne $old.peer -or $PeerExpiryReceipt.epoch -ne $old.epoch -or
                $PeerExpiryReceipt.timeoutSeconds -ne $expiry.TimeoutSeconds -or
                $PeerExpiryReceipt.tick -le $lastCleanTick -or $PeerExpiryReceipt.tick -ge $expiry.BeforeTick -or
                $expiry.BeforeTick -ge $tick -or !$commits.ContainsKey([string]$PeerExpiryReceipt.tick)) {
                throw 'Missing observed old-peer expiry before crash-away'
            }
            Assert-ObservationId $PeerExpiryReceipt.evidenceId 'peer expiry evidence'
            for ($priorTick = $lastCleanTick + 1; $priorTick -lt $expiry.BeforeTick; $priorTick++) {
                $step = $lane[[string]$priorTick]
                if ($step.snapshot.owner -eq $actorPlayers.A -and $step.beforeXMm -ne $step.afterXMm) {
                    throw 'Unexpected A movement before the post-expiry input target'
                }
            }
        }
        $checkpointTicks[$sample.Id] = $tick
        $state = $commits[[string]$tick]
        Assert-ObservationNumber $state.bodyId 'authority body' 1
        if (!$manifest.bodyId) { $manifest.bodyId = [string]$state.bodyId }
        $authority.Add(@{
            sample=$sample.Id; tick=$tick; bodyId=[string]$state.bodyId
            positionMm=$state.positionMm; revision=$state.revision; contacts=$state.contacts
            owner=(Get-ObservationOwner $state.owner $actors)
            cueIds=@($hostCues | Where-Object {$_.tick -gt $cueTick -and $_.tick -le $tick} | ForEach-Object {[string]$_.id})
        })
        $cueTick = $tick
        $lastTick = $tick
        foreach ($wanted in $sample.To) {
            $role = $roleByRecipient[$wanted]
            if (!$role) { throw 'Unrecognized frozen recipient' }
            if ($role -ceq 'BClean') { $lastCleanTick = $tick }
            $client = $clients[$role]
            $observed = $client.snapshots[[string]$tick]
            $publication = "$($client.binding.peer)/$($client.binding.epoch)/$tick"
            if (!$observed -or !$publications.ContainsKey($publication)) { throw 'Missing exact client checkpoint or host publication' }
            $deliveries = [Collections.Generic.List[string]]::new()
            while ($client.cueOffset -lt $client.cues.Count -and $client.cues[$client.cueOffset].deliveredThrough -le $tick) {
                $deliveries.Add($client.cues[$client.cueOffset].id)
                $client.cueOffset++
            }
            $actor,$epoch = $wanted.Split(':')
            $client.projected.Add(@{
                sample=$sample.Id; tick=$observed.tick; bodyId=$observed.bodyId
                recipient=$actor; epoch=[int]$epoch; process=$manifest.processes[$role]
                positionMm=$observed.positionMm; owner=(Get-ObservationOwner $observed.owner $actors)
                contacts=$observed.contacts; revision=$observed.revision; cueIds=$deliveries.ToArray()
            })
        }
    }
    $clientTraces = foreach ($role in 'A','B','BClean','BCrash') {
        $client = $clients[$role]
        if ($client.cueOffset -lt $client.cues.Count -and $client.cues[$client.cueOffset].deliveredThrough -le $lastTick) {
            throw 'Unassigned client cue inside the selected run'
        }
        @{schemaVersion=1;runId=$manifest.runId;sessionId=$manifest.sessionId;process=$manifest.processes[$role]
          droppedRecords=0;role=$role;rows=$client.projected.ToArray()}
    }

    $links = [Collections.Generic.List[object]]::new()
    $controlEvidence = @()
    if (@($Plan.Steps | Where-Object Action -CEQ 'Control').Count -or @($Launcher.controls | Where-Object scope).Count) {
        $stderr = @()
        if (@($Plan.Steps | Where-Object Control -CIn @('expired-generation','bad-second-command','bad-worker-reply')).Count) {
            $hostLogStem = [IO.Path]::GetFileNameWithoutExtension($records.Host.log)
            if ($records.Host.stderr -cne "$hostLogStem.stderr.log") { throw 'Missing owned host validator stderr capture' }
            $stderr = @(Read-ObservationLog $LogDirectory $records.Host.stderr)
        }
        $controlEvidence = @(Join-LiveNativeControlObservation $Launcher $Plan $records.Host $Expected $checkpointTicks $lane $clients `
            $roleByRecipient $publications $hostCues $hostWorker $stderr)
    }
    $joinedTicks = @{}
    $prefix = [Collections.Generic.List[object]]::new()
    $prefixWithoutLaneMotion = [Collections.Generic.List[object]]::new()
    $interrupted = $null
    $fresh = $null
    if ($checkpointTicks.ContainsKey('worker-interrupted') -or $InterruptionReceipt -or $Launcher.workerInterruption) {
        $observed = $Launcher.workerInterruption
        if (!$observed -or !$checkpointTicks.ContainsKey('fresh-worker-control') -or
            !$checkpointTicks.ContainsKey('worker-interrupted') -or $observed.hostProcess -ne $records.Host.identity -or
            $observed.authorityLog -cne "$($records.Host.trace).authority.jsonl") {
            throw 'Missing matching launcher worker interruption receipt'
        }
        if (!$controlEvidence.Count) { Assert-ObservationId $observed.evidenceId 'interruption evidence' }
        foreach ($field in 'controlTick','process','pid','requestId','requestTick','incarnation','qualificationSequence',
            'exchangeSequence','lostSequence','replacementSequence','replacementIncarnation','replacementProcess',
            'replacementShutdownSequence','recoveredExchangeSequence') {
            Assert-ObservationNumber $observed[$field] "launcher interruption $field" 1
        }
        if ($qualifications.Count -ne 1) { throw 'Missing or unrelated worker qualification observation' }
        $qualification = $qualifications[0]
        foreach ($field in 'tick','requestId','workerPid','requestedIncarnation','incarnation') {
            Assert-ObservationNumber $qualification[$field] "worker qualification $field" 1
        }
        if ($qualification.sequence -ne $observed.qualificationSequence -or $qualification.outcome -cne 'exited' -or
            $null -ne $qualification.refusal -or $null -ne $qualification.failure -or $null -ne $qualification.osErrorKind -or
            $qualification.workerPid -ne $observed.pid -or $qualification.incarnation -ne $observed.incarnation -or
            $qualification.requestedIncarnation -ne $qualification.incarnation -or
            $qualification.tick -ne $observed.requestTick -or $qualification.requestId -ne $observed.requestId -or
            $qualification.tick -lt $observed.controlTick) {
            throw 'Worker qualification does not confirm the selected owned exchange exit'
        }
        $controls = @($Launcher.controls | Where-Object {
            $_.name -ceq 'worker-interrupted' -and $_.evidenceId -ceq $observed.evidenceId -and $_.tick -eq $observed.controlTick
        })
        if ($controlEvidence.Count) {
            $recoveryControl = @($Launcher.controls | Where-Object name -CEQ 'fresh-worker-control')
            if ($controls.Count -ne 1 -or $controls[0].workerIncarnation -ne $qualification.incarnation -or
                $recoveryControl.Count -ne 1 -or $recoveryControl[0].workerIncarnation -ne $observed.replacementIncarnation) {
                throw 'Worker qualification differs from the bound native control receipts'
            }
        }
        $oldProcess = @($Launcher.workers | Where-Object identity -EQ $observed.process)
        $newProcess = @($Launcher.workers | Where-Object identity -EQ $observed.replacementProcess)
        if ($oldProcess.Count -ne 1 -or $oldProcess[0].pid -ne $qualification.workerPid -or
            $oldProcess[0].hostPid -ne $records.Host.pid -or $oldProcess[0].stop -cne 'deliberate-interruption' -or
            ($oldProcess[0].exit -isnot [int] -and $oldProcess[0].exit -isnot [long]) -or !$oldProcess[0].exit -or
            ($null -ne $qualification.exitCode -and $qualification.exitCode -ne $oldProcess[0].exit)) {
            throw 'Interrupted worker lacks matching actual child exit'
        }
        $incarnation = [string]$qualification.incarnation
        $loss = $workerLost[$incarnation]
        $ready = $workerReady[$incarnation]
        $newIncarnation = [string]$observed.replacementIncarnation
        $newReady = $workerReady[$newIncarnation]
        $newStop = $workerShutdown[$newIncarnation]
        if (!$ready -or $ready.workerPid -ne $qualification.workerPid -or $ready.sequence -ge $qualification.sequence -or
            !$loss -or $ready.sequence -ge $loss.sequence -or $loss.sequence -ne $observed.lostSequence -or
            $loss.workerPid -ne $qualification.workerPid -or $loss.failure.kind -cne 'exited' -or
            ($null -ne $loss.failure.exitCode -and $loss.failure.exitCode -ne $oldProcess[0].exit) -or
            $observed.replacementIncarnation -le $qualification.incarnation -or $newProcess.Count -ne 1 -or
            $newProcess[0].pid -eq $qualification.workerPid -or $newProcess[0].hostPid -ne $records.Host.pid -or
            !$newReady -or $newReady.sequence -le $loss.sequence -or $newReady.sequence -ne $observed.replacementSequence -or
            $newReady.workerPid -ne $newProcess[0].pid -or !$newStop -or $newStop.sequence -ne $observed.replacementShutdownSequence -or
            $newStop.workerPid -ne $newProcess[0].pid -or $newStop.sequence -le $observed.recoveredExchangeSequence -or
            $newReady.sequence -ge $observed.recoveredExchangeSequence) {
            throw 'Worker interruption loss or replacement lifecycle differs from sidecar'
        }
        $event = $hostWorker["$incarnation/$($qualification.requestId)"]
        $atInterruption = if ($event) { $lane[[string]$event.tick] }
        $nonReply = $event -and ($event.outcome -cin 'expired','unavailable' -or
            ($event.outcome -ceq 'fault' -and $event.failure.kind -ceq 'exited' -and
             ($null -eq $event.failure.exitCode -or $event.failure.exitCode -eq $oldProcess[0].exit)))
        if ($controls.Count -ne 1 -or !$nonReply -or $event.workerPid -ne $qualification.workerPid -or
            $event.sequence -ne $observed.exchangeSequence -or $event.sequence -le $ready.sequence -or
            $event.requestTick -ne $qualification.tick -or $event.tick -ne $qualification.tick -or
            $null -ne $event.returnedRequestId -or $null -ne $event.returnedIncarnation -or
            $event.tick -gt $checkpointTicks['worker-interrupted'] -or !$atInterruption -or
            $null -eq $atInterruption.beforeXMm -or $null -eq $atInterruption.afterXMm -or
            $atInterruption.beforeXMm -ne $atInterruption.afterXMm) {
            throw 'Unproven worker interruption or committed effect at interrupted tick'
        }
        $proof = @{
            schemaVersion=1;kind='worker-interrupted';runId=$Launcher.runId;sessionId=$Launcher.sessionId
            authorityProcess=$records.Host.identity;workerPid=$qualification.workerPid;incarnation=$qualification.incarnation
            requestId=$qualification.requestId;tick=$observed.controlTick;exitCode=$oldProcess[0].exit;evidenceId=$observed.evidenceId
        }
        if ($InterruptionReceipt) {
            foreach ($field in $proof.Keys) {
                if ($InterruptionReceipt[$field] -cne $proof[$field]) { throw 'Independent interruption receipt differs from observed sources' }
            }
        }
        $interrupted = @{ proof=$proof; loss=$loss; event=$event; qualification=$qualification; launcher=$observed }
    } elseif ($qualifications.Count) {
        throw 'Unrelated worker qualification observation'
    }
    $workers = @{}
    foreach ($record in $Launcher.workers) {
        Assert-ObservationNumber $record.pid 'worker PID' 1
        Assert-ObservationNumber $record.identity 'worker process identity' 1
        $started = [DateTimeOffset]::MinValue
        if (![DateTimeOffset]::TryParse([string]$record.startedAt, [ref]$started) -or
            !$processBirths.Add("$($record.pid)/$($started.UtcDateTime.Ticks)")) {
            throw 'Missing or duplicate worker process birth identity'
        }
        if ($record.role -cne 'Worker' -or $record.hostPid -ne $records.Host.pid -or $record.log -cne 'worker.log' -or
            !$record.startedAt -or $null -eq $record.exit -or $workers.ContainsKey([string]$record.pid)) {
            throw 'Missing independently identified worker process exit'
        }
        $workers[[string]$record.pid] = $record
    }
    $workerNames = @(Get-ChildItem -LiteralPath $LogDirectory -Filter 'worker.log*' -File -ErrorAction Stop |
        Where-Object { $_.Name -cmatch '\Aworker\.log(?:\.incarnation-[1-9][0-9]*)?\z' } | Select-Object -ExpandProperty Name)
    if (!$workers.Count -or $workerNames.Count -ne $workers.Count -or 'worker.log' -cnotin $workerNames) {
        throw 'Missing or extra independently observed worker logs'
    }
    $workerTraces = foreach ($name in $workerNames) {
        $recordsForWorker = @(Read-ObservationJson @(Read-ObservationLog $LogDirectory $name))
        $end = $recordsForWorker[-1]
        $hasFooter = $end.kind -ceq 'worker_footer'
        Assert-ObservationNumber $end.incarnation 'worker incarnation' 1
        Assert-ObservationNumber $end.pid 'worker PID' 1
        $incarnation = $end.incarnation
        $pidKey = [string]$end.pid
        $ready = $workerReady[[string]$incarnation]
        if (!$workers.ContainsKey($pidKey) -or $manifest.workers.ContainsKey([string]$incarnation) -or
            ($name -cne 'worker.log' -and $name -cne "worker.log.incarnation-$incarnation") -or
            $end.schemaVersion -ne 1 -or !$ready -or $ready.workerPid -ne $end.pid) {
            throw 'Missing complete worker footer or worker identity mismatch'
        }
        $record = $workers[$pidKey]
        [void]$workers.Remove($pidKey)
        $isInterrupted = $interrupted -and $incarnation -eq $interrupted.proof.incarnation
        if ($isInterrupted) {
            if ($hasFooter -or $record.pid -ne $interrupted.proof.workerPid -or $record.exit -ne $interrupted.proof.exitCode -or
                $ready.sequence -ge $interrupted.loss.sequence -or $workerShutdown.ContainsKey([string]$incarnation)) {
                throw 'Interrupted worker lacks matching actual child exit or has conflicting terminal evidence'
            }
            $rows = $recordsForWorker
        } else {
            $shutdown = $workerShutdown[[string]$incarnation]
            if (!$hasFooter -or $end.complete -isnot [bool] -or !$end.complete -or $record.exit -ne 0 -or
                !$shutdown -or $shutdown.workerPid -ne $record.pid -or $shutdown.clean -isnot [bool] -or !$shutdown.clean -or
                $shutdown.sequence -le $ready.sequence -or $workerLost.ContainsKey([string]$incarnation)) {
                throw 'Missing complete worker footer or clean worker shutdown'
            }
            $rows = if ($recordsForWorker.Count -gt 1) { $recordsForWorker[0..($recordsForWorker.Count-2)] }
            Assert-ObservationSequence @($rows) $end.attemptedRecords $end.writtenRecords $end.droppedRecords
        }
        $sequence = 0
        $observations = @(
            foreach ($row in $rows) {
                $sequence++
                if ($row.kind -cne 'worker_completion' -or $row.schemaVersion -ne 1 -or
                    $row.pid -ne $record.pid -or $row.incarnation -ne $incarnation -or $row.sequence -ne $sequence) {
                    throw 'Worker completion producer identity mismatch'
                }
                Assert-ObservationId $row.requestId 'worker request'
                Assert-ObservationId $row.outcome 'worker outcome'
                Assert-ObservationNumber $row.requestTick 'worker request tick' 1
                $key = "$incarnation/$($row.requestId)"
                $hostEvent = $hostWorker[$key]
                if (!$hostEvent -or $hostEvent.requestTick -ne $row.requestTick -or
                    $null -eq $hostEvent.workerPid -or $hostEvent.workerPid -ne $record.pid -or
                    $hostEvent.sequence -le $ready.sequence -or
                    (!$isInterrupted -and $hostEvent.sequence -ge $shutdown.sequence) -or
                    $joinedTicks.ContainsKey($key)) { throw 'Worker PID, request or tick correlation mismatch' }
                $joinedTicks[$key] = $hostEvent.tick
                if ($isInterrupted) {
                    if ($hostEvent.tick -ge $interrupted.qualification.tick -or $hostEvent.sequence -le $ready.sequence -or
                        $hostEvent.sequence -ge $interrupted.loss.sequence) {
                        throw 'Unproven pre-interruption committed prefix'
                    }
                    $link = @{requestId=$row.requestId;requestTick=$row.requestTick;hostTick=$hostEvent.tick}
                    if (Test-ObservedWorkerCommit $hostEvent $row $lane) { $prefix.Add($link) }
                    else {
                        $observedLane = $lane[[string]$hostEvent.tick]
                        $sameReply = $row.outcome -ceq 'reply' -and $hostEvent.outcome -ceq 'reply' -and
                            [string]$hostEvent.returnedRequestId -ceq $row.requestId -and $hostEvent.returnedIncarnation -eq $incarnation
                        $sameFault = $row.outcome -cin 'module','trap','fuel','deadline','refused','internal' -and $hostEvent.outcome -ceq 'fault'
                        if ((!$sameReply -and !$sameFault) -or !$observedLane -or $null -eq $observedLane.beforeXMm -or
                            $null -eq $observedLane.afterXMm -or $observedLane.beforeXMm -ne $observedLane.afterXMm) {
                            throw 'Unproven pre-interruption committed prefix'
                        }
                        $prefixWithoutLaneMotion.Add($link)
                    }
                    continue
                }
                if ($interrupted -and $incarnation -eq $interrupted.launcher.replacementIncarnation -and
                    $record.identity -eq $interrupted.launcher.replacementProcess -and
                    $hostEvent.sequence -eq $interrupted.launcher.recoveredExchangeSequence -and
                    $ready.sequence -gt $interrupted.loss.sequence -and
                    $hostEvent.tick -gt $checkpointTicks['worker-interrupted'] -and
                    $hostEvent.tick -le $checkpointTicks['fresh-worker-control'] -and
                    (Test-ObservedWorkerCommit $hostEvent $row $lane)) {
                    $fresh = @{incarnation=$incarnation;process=[string]$record.identity;requestId=$row.requestId;hostTick=$hostEvent.tick}
                }
                $checkpoint = $authority | Where-Object tick -GE $hostEvent.tick | Select-Object -First 1
                if ($checkpoint) {
                    $links.Add(@{sample=$checkpoint.sample;tick=$checkpoint.tick;requestId=$row.requestId
                        requestTick=$row.requestTick;incarnation=$incarnation})
                    @{requestId=$row.requestId;requestTick=$row.requestTick;outcome=$row.outcome}
                }
            }
        )
        if ($isInterrupted) { continue }
        if (!$observations.Count) { throw 'Worker incarnation has no matched checkpoint observations' }
        $manifest.workers[[string]$incarnation] = [string]$record.identity
        @{schemaVersion=1;runId=$manifest.runId;sessionId=$manifest.sessionId;process=[string]$record.identity
          droppedRecords=$end.droppedRecords;incarnation=$incarnation;rows=$observations}
    }
    if ($interrupted -and (!$prefix.Count -or !$fresh)) { throw 'Missing verified interrupted prefix or fresh post-restart commit' }
    foreach ($key in $hostWorker.Keys) {
        $event = $hostWorker[$key]
        if ($event.tick -le $lastTick -and $event.outcome -cin 'reply','fault' -and !$joinedTicks.ContainsKey($key)) {
            throw 'Missing independently observed worker completion'
        }
    }
    $hostTrace = @{schemaVersion=1;runId=$manifest.runId;sessionId=$manifest.sessionId;process=$manifest.processes.authority
        droppedRecords=$footer.droppedRecords;rows=$authority.ToArray();workerLinks=$links.ToArray()}
    $capture = Join-LiveObservation -Manifest $manifest -HostTrace $hostTrace -ClientTraces @($clientTraces) -WorkerTraces @($workerTraces) -Expected $Expected
    foreach ($row in $capture.worker) { $row['hostTick'] = $joinedTicks["$($row.incarnation)/$($row.requestId)"] }
    if ($controlEvidence.Count) { $capture['nativeControls'] = $controlEvidence }
    if ($interrupted) {
        $capture['interruptedWorker'] = [ordered]@{
            status='incomplete-prefix-only'; terminalRecordPresent=$false; incarnation=$interrupted.proof.incarnation
            qualificationSequence=$interrupted.qualification.sequence; exchangeSequence=$interrupted.event.sequence
            committedPrefix=$prefix.ToArray(); observedWithoutLaneMotion=$prefixWithoutLaneMotion.ToArray(); restart=$fresh
        }
    }
    $capture['clientViews'] = @(
        foreach ($role in 'A','B','BClean','BCrash') {
            $view = $clients[$role].view
            @{role=$role;process=$manifest.processes[$role];tick=$view.tick;bodyId=$view.bodyId}
        }
    )
    $capture
}
