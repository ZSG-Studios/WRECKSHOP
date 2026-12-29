function Assert-LiveTime($Context) {
    if ($Context.clock.Elapsed.TotalSeconds -ge $Context.timeoutSeconds) { throw 'Session deadline expired' }
    foreach ($role in $Context.active.Keys) {
        $child = $Context.active[$role]
        if ($child.process.HasExited) { throw "$role exited early with code $($child.process.ExitCode)" }
        # Receiver-only sample on the existing owned stdout file, independent of capture header.
        # No producer timestamp, complete line, baseline or admission is implied by positive length.
        if ($role -ceq 'BClean' -and $child.record.attempt -eq 2 -and $Context.Contains('rejoin') -and $Context.rejoin) {
            if (!$child.record.Contains('stdoutVisibility')) {
                $child.record.stdoutVisibility = [ordered]@{
                    Clock='launcher-stopwatch'; TicksPerSecond=[Diagnostics.Stopwatch]::Frequency
                    Status='pending'; LastEmptyBeforeTicks=$null; LastEmptyAfterTicks=$null
                    FirstPositiveBeforeTicks=$null; FirstPositiveAfterTicks=$null; ObservedLength=$null
                }
            }
            $visibility = $child.record.stdoutVisibility
            if ($visibility.Status -ceq 'pending') {
                try {
                    $before = $Context.clock.ElapsedTicks
                    $length = $child.streams[0].Length
                    $after = $Context.clock.ElapsedTicks
                    if ($length -gt 0) {
                        $visibility.FirstPositiveBeforeTicks=$before; $visibility.FirstPositiveAfterTicks=$after
                        $visibility.ObservedLength=$length; $visibility.Status='receiver-visible'
                    } else {
                        $visibility.LastEmptyBeforeTicks=$before; $visibility.LastEmptyAfterTicks=$after
                    }
                } catch { $visibility.Status='unavailable' }
            }
        }
        foreach ($pump in $child.pumps) {
            if ($pump.IsFaulted -or $pump.IsCanceled) { throw "$role log capture failed" }
        }
    }
}

function Read-LiveTick([string] $Line, [bool] $Authority) {
    if ($Authority) {
        if ($Line -cnotmatch '"kind":"laneCommit"') { return }
        $row = ConvertFrom-Json -InputObject $Line -AsHashtable
        if (($row.tick -isnot [long] -and $row.tick -isnot [int]) -or $row.tick -lt 0) {
            throw 'Invalid observed authority tick'
        }
        if ($row.kind -cne 'laneCommit' -or $row.snapshotStatus -cne 'observed' -or !$row.snapshot) {
            throw 'Authority observation lacks its canonical snapshot'
        }
        return @{ tick=[long]$row.tick; baseline=$false }
    }
    if ($Line -cmatch '\Aclient_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=[0-9]+ .+ baseline=(true|false)\z') {
        @{ tick=[long]$Matches[2]; epoch=[long]$Matches[1]; baseline=$Matches[3] -ceq 'true' }
    }
}

function Get-LiveHostTick($Context) {
    if (!$Context.active.ContainsKey('Host')) { throw 'Host is unavailable for a live tick observation' }
    $path = Join-Path $Context.paths.logs $Context.active.Host.record.authority
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
    # Snapshot a bounded tail from the live writer. A nested closing brace is
    # not a record boundary. Only bytes framed by a newline can be parsed.
    $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        $length = $stream.Length
        $count = [int][Math]::Min(65536, $length)
        $offset = $length - $count
        $stream.Position = $offset
        $reader = [IO.BinaryReader]::new($stream)
        $bytes = $reader.ReadBytes($count)
        if ($bytes.Length -ne $count) { throw 'Authority sidecar changed while reading its buffered tail' }
    } finally { $stream.Dispose() }
    $lastNewline = [Array]::LastIndexOf($bytes, [byte]10)
    if ($lastNewline -lt 0) { return }
    $start = if ($offset) { [Array]::IndexOf($bytes, [byte]10) + 1 } else { 0 }
    if ($lastNewline -le $start) { return }
    $tail = [Text.UTF8Encoding]::new($false, $true).GetString($bytes, $start, $lastNewline - $start)
    $lines = $tail.Split([char]10)
    for ($index = $lines.Count - 1; $index -ge 0; $index--) {
        $observation = Read-LiveTick $lines[$index] $true
        if ($observation) { return $observation.tick }
    }
}

function Read-LiveLogLines($Cursor) {
    $buffer = [char[]]::new(8192)
    $count = $Cursor.reader.Read($buffer, 0, $buffer.Length)
    if (!$count) { return $false }
    $lines = ($Cursor.pending + [string]::new($buffer, 0, $count)).Split([char]10)
    $Cursor.pending = $lines[-1]
    for ($index = 0; $index -lt $lines.Count - 1; $index++) {
        $Cursor.queued.Enqueue($lines[$index].TrimEnd([char]13))
    }
    if ($Cursor.pending.Length -gt 65536) { throw 'Observation has an oversized unterminated line' }
    $true
}

function Get-LivePreStartWaitSeconds($CurrentTick, [long] $AnchorTick) {
    if ($null -eq $CurrentTick -or $CurrentTick -ge $AnchorTick) { return 30 }
    30 + [int][Math]::Ceiling(($AnchorTick - $CurrentTick) / 60.0)
}

function Assert-LiveAuthorityIdentity($Header, $Context, $Record) {
    if ($Header.kind -cne 'authorityCapture' -or $Header.schemaVersion -ne 1 -or
        $Header.runId -ne $Context.identity -or $Header.sessionId -ne $Context.identity -or $Header.process -ne $Record.identity) {
        throw 'Authority capture header does not match the observed host process'
    }
}

function Get-LiveObservedAdmission($Admissions, $Epoch) {
    $matches = @($Admissions | Where-Object epoch -EQ $Epoch)
    if ($matches.Count -ne 1) { throw 'Peer retirement requires an unambiguous host admission for the client epoch' }
    $entry = $matches[0]
    foreach ($key in 'peer','epoch','player') {
        if (($entry[$key] -isnot [long] -and $entry[$key] -isnot [int]) -or $entry[$key] -le 0) {
            throw 'Peer retirement admission has an invalid identity'
        }
    }
    $entry
}

function Confirm-LivePeerExpiry($Row, $First, $Old, $CrashTick, $Expiry, $Admissions) {
    $admitted = Get-LiveObservedAdmission $Admissions $Old.baselineEpoch
    $firstAdmission = Get-LiveObservedAdmission $Admissions $First.baselineEpoch
    if (!$First.baselineEpoch -or !$Old.baselineEpoch -or $admitted.sequence -ge $Row.sequence -or
        $firstAdmission.sequence -ge $admitted.sequence -or $admitted.player -ne $firstAdmission.player -or
        $admitted.peer -eq $firstAdmission.peer) {
        throw 'Peer retirement does not identify the separately admitted B attempt'
    }
    foreach ($key in 'peer','epoch','player','tick','timeoutSeconds','idleMilliseconds') {
        if (($Row[$key] -isnot [long] -and $Row[$key] -isnot [int]) -or $Row[$key] -le 0) {
            throw "Peer retirement has an invalid $key"
        }
    }
    if ($Row.peer -ne $admitted.peer -or $Row.player -ne $admitted.player -or $Row.epoch -ne $admitted.epoch -or
        $Row.kind -cne 'retiredPeer' -or $Row.reason -cne 'timeout' -or $Row.timeoutSeconds -ne $Expiry.TimeoutSeconds -or
        $Row.idleMilliseconds -lt (1000 * $Expiry.TimeoutSeconds) -or $Row.tick -le $CrashTick -or $Row.tick -ge $Expiry.BeforeTick) {
        throw 'Peer retirement does not prove the matching timeout after crash and before A takes control'
    }
    [ordered]@{
        role=$Old.role; attempt=$Old.attempt; process=$Old.identity; firstEpoch=$First.baselineEpoch
        peer=$admitted.peer; player=$admitted.player; epoch=$admitted.epoch
        admissionSequence=$admitted.sequence; firstAdmissionSequence=$firstAdmission.sequence
        sequence=$Row.sequence; tick=$Row.tick; timeoutSeconds=$Row.timeoutSeconds
        idleMilliseconds=$Row.idleMilliseconds; reason=$Row.reason; beforeTick=$Expiry.BeforeTick
        crashObservedTick=$CrashTick
    }
}

function Wait-LivePeerExpiry($Context, $HostRecord, $Signal, [Diagnostics.Stopwatch] $Timer, [int] $Seconds) {
    $expiry = $Signal.RequiresPeerExpiry
    if ($Signal.SourceRole -cne 'Host' -or $expiry.Player -cne 'B' -or $expiry.ProcessRole -cne 'BClean' -or
        $expiry.Attempt -ne 2 -or $expiry.TimeoutSeconds -ne 10 -or
        !$expiry.BeforeTick -or $expiry.BeforeTick -ge $Signal.Tick) { throw 'Peer retirement selector differs from the materialized plan' }
    $clients = @($Context.children | ForEach-Object { $_.record })
    $first = @($clients | Where-Object role -CEQ 'B')
    $old = @($clients | Where-Object role -CEQ $expiry.ProcessRole)
    if ($first.Count -ne 1 -or $first[0].attempt -ne 1 -or !$first[0].baselineEpoch -or
        $old.Count -ne 1 -or $old[0].attempt -ne $expiry.Attempt -or !$old[0].baselineEpoch -or
        !$old[0].crashObservedTick -or $old[0].stopDiagnostics.verdict -cne 'crash-exit' -or
        $Context.active.ContainsKey($expiry.ProcessRole)) { throw 'Peer retirement lacks the matching observed B crash' }
    $path = Join-Path $Context.paths.logs $HostRecord.authority
    $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    $cursor = @{reader=[IO.StreamReader]::new($stream); pending=''; queued=[Collections.Generic.Queue[string]]::new()}
    try {
        $lineNumber = 0L
        $admissions = [Collections.Generic.List[object]]::new()
        while ($Timer.Elapsed.TotalSeconds -lt $Seconds) {
            Assert-LiveTime $Context
            $read = Read-LiveLogLines $cursor
            while ($cursor.queued.Count) {
                $lineNumber++
                $row = ConvertFrom-Json -InputObject $cursor.queued.Dequeue() -AsHashtable
                if ($lineNumber -eq 1) {
                    Assert-LiveAuthorityIdentity $row $Context $HostRecord
                    continue
                }
                if ($row.sequence -ne $lineNumber - 1) { throw 'Peer retirement authority sequence has a gap' }
                switch -CaseSensitive ($row.kind) {
                    admittedPeer { $admissions.Add($row) }
                    retiredPeer {
                        if ($row.epoch -ne $old[0].baselineEpoch) { continue }
                        $proof = Confirm-LivePeerExpiry $row $first[0] $old[0] $old[0].crashObservedTick $expiry $admissions
                        $latest = Get-LiveHostTick $Context
                        if ($null -eq $latest -or $latest -ge $expiry.BeforeTick) {
                            throw 'Peer retirement evidence arrived after the A take deadline'
                        }
                        return $proof
                    }
                    laneCommit {
                        if ($row.tick -ge $expiry.BeforeTick) { throw 'Peer retirement missing before the A take deadline' }
                    }
                }
            }
            if (!$read) { Start-Sleep -Milliseconds 25 }
        }
        throw 'Peer retirement producer evidence is missing or timed out'
    } finally { $cursor.reader.Dispose() }
}

function Wait-LiveSignal($Context, [string] $Name, $Signal, [int] $Seconds = 30, [Diagnostics.Stopwatch] $Timer) {
    $role = $Signal.SourceRole
    $child = $Context.active[$role]
    if (!$child) { throw "Observation role is missing: $role" }
    $log = switch -CaseSensitive ($Signal.Kind) {
        HostReady { $child.record.log }
        BlankMenuCamera { 'blank-observation.json' }
        ConfirmedTick { if ($role -ceq 'Host') { $child.record.authority } else { $child.record.log } }
        ConfirmedTickAfterPeerExpiry { $child.record.authority }
        FirstBaseline { $child.record.log }
        ContactDenialOriginalA { $child.record.trace }
        default { throw "Unknown observation kind for $Name" }
    }
    $blank = $Signal.Kind -ceq 'BlankMenuCamera'
    $location = if ($blank) { $Context.paths.validation } else { $Context.paths.logs }
    $path = Join-Path $location $log
    $nextWorker = [TimeSpan]::Zero
    if (!$Timer) { $Timer = [Diagnostics.Stopwatch]::StartNew() }
    $retirement = if ($Signal.Kind -ceq 'ConfirmedTickAfterPeerExpiry') {
        Wait-LivePeerExpiry $Context $child.record $Signal $Timer $Seconds
    }
    while ($Timer.Elapsed.TotalSeconds -lt $Seconds) {
        Assert-LiveTime $Context
        if ($Timer.Elapsed -ge $nextWorker) {
            Find-LiveWorker $Context
            $nextWorker = $Timer.Elapsed.Add([TimeSpan]::FromSeconds(1))
        }
        if ($blank) {
            if ([IO.File]::Exists($path)) {
                $witness = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable -NoEnumerate
                if ($witness -isnot [System.Collections.IDictionary] -or $witness.runId -isnot [string] -or $witness.runId -cne $Context.runId -or
                    $witness.process -isnot [long] -or $witness.process -ne $child.record.identity -or
                    $witness.observer -isnot [string] -or [string]::IsNullOrWhiteSpace($witness.observer) -or
                    $witness.frameSha256 -isnot [string] -or
                    $witness.menuObserved -isnot [bool] -or !$witness.menuObserved -or
                    $witness.cameraObserved -isnot [bool] -or !$witness.cameraObserved -or !$witness.observer) {
                    throw 'Blank menu/camera witness does not match this run and process'
                }
                $visual = Get-LiveVisualEvidence $Context $child
                $frame = @($visual.frames | Where-Object name -CEQ 'blank.png')
                if (!$visual.blankExtraction -or $frame.Count -ne 1 -or
                    $witness.frameSha256 -cne $frame[0].sha256) {
                    throw 'Blank witness needs the matching extraction and rendered frame digest'
                }
                Assert-LiveTime $Context
                if ($Timer.Elapsed.TotalSeconds -ge $Seconds) { break }
                $Context.phases.Add(@{
                    signal=$Name; role=$role; attempt=$child.record.attempt; process=$child.record.identity
                    evidence=$log; frameSha256=$frame[0].sha256
                    elapsedSeconds=[Math]::Round($Timer.Elapsed.TotalSeconds, 3)
                })
                return
            }
        } elseif ($Signal.Kind -ceq 'ContactDenialOriginalA') {
            $observed=Get-LiveContactOriginalAObservation $Context
            if($observed){
                $null=Start-LiveContactDenialPassiveBFromOriginalA $Context $observed.Allocation $observed.Host $observed.Client $observed.ScriptObservationRef
                $Context.phases.Add(@{signal=$Name;role=$role;attempt=1;process=$child.record.identity;
                    captureRef=$observed.Client.CaptureRef;scriptObservationRef=$observed.ScriptObservationRef})
                return
            }
        } else {
            $cursor = $Context.cursors[$log]
            if (!$cursor -and [IO.File]::Exists($path)) {
                $stream = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
                $cursor = @{reader=[IO.StreamReader]::new($stream); pending=''; queued=[Collections.Generic.Queue[string]]::new(); line=0}
                $Context.cursors[$log] = $cursor
                $child.cursors += $cursor
            }
            if ($cursor) {
                $read = Read-LiveLogLines $cursor
                while ($cursor.queued.Count) {
                    $line = $cursor.queued.Dequeue()
                    $cursor.line++
                    $observation = $null
                    if ($Signal.Kind -ceq 'HostReady') {
                        if ($line -cne 'wreckshop server online') { continue }
                    } else {
                        $observation = Read-LiveTick $line ($role -ceq 'Host')
                        if (!$observation) { continue }
                        $limit = if ($Signal.Kind -ceq 'FirstBaseline') { $Signal.ByTick } else { $Signal.Tick }
                        if ($observation.tick -gt $limit) { throw "Observation passed the permitted tick for $Name" }
                        if ($Signal.Kind -ceq 'FirstBaseline') {
                            if (!$observation.baseline) { continue }
                            if (!$observation.epoch -or $child.record.baselineEpoch) { throw 'Invalid first baseline epoch' }
                            $child.record.baselineEpoch = $observation.epoch
                        } elseif ($observation.tick -ne $limit) { continue }
                        if ($role -cne 'Host' -and $observation.epoch -ne $child.record.baselineEpoch) {
                            throw 'Recipient observation changed epoch within an attempt'
                        }
                    }
                    $phase = @{
                        signal=$Name; role=$role; attempt=$child.record.attempt; process=$child.record.identity
                        log=$log; line=$cursor.line; tick=$observation.tick; epoch=$observation.epoch
                    }
                    if (Test-LiveInnerSelected $Context) {
                        $null=Read-LiveContactOriginalPrefix $Context $role
                        $null=Read-LiveContactOriginalPrefix $Context Host
                    }
                    if ($retirement) { $phase.peerRetirement = $retirement }
                    $Context.phases.Add($phase)
                    return
                }
                if ($read) { continue }
            }
        }
        Start-Sleep -Milliseconds 100
    }
    throw "Missing observed phase '$Name' for $role"
}

function Confirm-LiveStopTrace([string] $Role, [string] $Mode, $Epoch, [int] $ExitCode, [string[]] $Stdout, [string[]] $Errors) {
    if ($Mode -ceq 'Crash') {
        if (!$ExitCode -or $Stdout.Count -or $Errors.Count) { throw "$Role did not produce a distinct crash exit" }
        return @{ verdict='crash-exit'; epoch=$Epoch }
    }
    if ($ExitCode -or $Errors.Count) { throw "$Role did not finish its ordinary stop" }
    if ($Role -ceq 'Host') {
        if (($Stdout -join '|') -cne 'host_stop phase=requested|host_stop phase=complete') {
            throw 'Host requested/complete diagnostics missing or out of order'
        }
        return @{ verdict='host-complete' }
    }
    if ($Role -cin @('Blank','Incompatible')) {
        if ($Stdout.Count -ne 1 -or $Stdout[0] -cne 'client_leave phase=local_exit scope=no_session epoch=none') {
            throw "$Role local exit diagnostic missing or ambiguous"
        }
        $verdict = if ($Role -ceq 'Blank') { 'blank-local-exit' } else { 'protocol-local-exit' }
        return @{ verdict=$verdict }
    }
    if (!$Epoch -or $Stdout.Count -ne 2 -or
        $Stdout[0] -cnotmatch "\Aclient_leave phase=requested scope=local epoch=$Epoch tick=([0-9]+)\z") {
        throw "$Role leave request does not match the observed epoch"
    }
    $tick = [long]$Matches[1]
    if ($Stdout[1] -cne "client_leave phase=disconnected scope=local epoch=$Epoch") {
        throw "$Role disconnect did not follow the matching leave request"
    }
    @{ verdict='client-local-disconnect'; epoch=$Epoch; requestedTick=$tick; hostRetirement='pending independent observation' }
}

# Public stdout joins only. PNG inspection and live acceptance remain separate.
function ConvertFrom-LiveFrameLine([string] $Line, [int] $Number) {
    $fields = @{ line = $Number }
    foreach ($field in [regex]::Matches($Line, ' (?<key>[a-z][a-z0-9_]*)=(?<value>.*?)(?= [a-z][a-z0-9_]*=|$)')) {
        $fields.Add($field.Groups['key'].Value, $field.Groups['value'].Value)
    }
    $fields
}

function Read-LoggedFramePath([string] $Value) {
    $path = ConvertFrom-Json -InputObject $Value -NoEnumerate -ErrorAction Stop
    if ($path -isnot [string]) { throw 'Readback path is not a string' }
    if ($path.StartsWith('\\?\')) { return $path.Substring(4) }
    $path
}

function Read-LiveCameraVector([string] $Value, [int] $Length) {
    if ($Value -cnotmatch '\ASome\((\[.*\])\)\z') { throw 'Missing camera vector' }
    $parts = ConvertFrom-Json -InputObject $Matches[1] -NoEnumerate -ErrorAction Stop
    if ($parts -isnot [array] -or $parts.Count -ne $Length) { throw 'Unexpected camera vector length' }
    foreach ($v in $parts) {
        if (($v -isnot [long] -and $v -isnot [double]) -or ![double]::IsFinite($v)) {
            throw 'Invalid camera vector component'
        }
    }
    $parts
}

function Read-LiveFrameScene($Extraction, $Readback, [string] $Kind, [string] $Path) {
    $screen = if ($Kind -ceq 'blank') { 'Blank' } else { 'Movement' }
    if ($Readback.kind -cne $Kind -or $Readback.bevy_frame -cnotmatch '\A[0-9]+\z' -or
        $Extraction.bevy_frame -cne $Readback.bevy_frame -or $Extraction.line -ge $Readback.line -or
        $Readback.screen -cne $screen -or $Extraction.screen -cne $screen -or
        $Extraction.confirmed_tick -cne $Readback.confirmed_tick -or $Extraction.cue_id -cne $Readback.cue_id -or
        $Extraction.ui_mode -cne 'true' -or $Extraction.ui_controls -cne 'true' -or $Extraction.visible_floor -cne 'true') {
        throw 'Readback and extraction disagree or the expected layout or floor was absent'
    }
    if ((Read-LoggedFramePath $Readback.path) -ine $Path) { throw 'Readback path does not match the expected process PNG' }
    if ($Readback.width -cnotmatch '\A[1-9][0-9]*\z' -or $Readback.height -cnotmatch '\A[1-9][0-9]*\z' -or
        $Extraction.viewport -cne "Some([$($Readback.width), $($Readback.height)])") {
        throw 'Camera extent and readback dimensions disagree'
    }
    if ($screen -ceq 'Blank') {
        if ($Extraction.epoch -cne 'None' -or $Readback.confirmed_tick -cne 'None' -or
            $Extraction.owner -cne 'None' -or $Readback.cue_id -cne 'None' -or
            $Extraction.visible_body_m -cne 'None' -or $Extraction.visible_sensor_cue -cne 'false') {
            throw 'Blank extraction contains movement state'
        }
    } elseif ($Extraction.epoch -cnotmatch '\ASome\([0-9]+\)\z' -or
        $Readback.confirmed_tick -cnotmatch '\ASome\([0-9]+\)\z' -or
        $Extraction.ui_tick -cne 'true' -or $Extraction.ui_owner -cne 'true') {
        throw 'Movement extraction lacks confirmed state or HUD'
    } else {
        $null = Read-LiveCameraVector $Extraction.visible_body_m 3
    }
    if ($Kind -ceq 'contact' -and ($Readback.cue_id -cnotmatch '\ASome\([0-9]+\)\z' -or
        $Extraction.ui_cue -cne 'true' -or $Extraction.visible_sensor_cue -cne 'true')) {
        throw 'Contact extraction lacks the HUD cue or world cue'
    }
    $orientation = @(Read-LiveCameraVector $Extraction.camera_xyzw 4)
    if (!@($orientation | Where-Object { $_ -ne 0 }).Count) { throw 'Zero camera quaternion' }
    @{ position = @(Read-LiveCameraVector $Extraction.camera_m 3); orientation = $orientation }
}

function Assert-LiveControlFrame($Extraction, [uint64] $Pf1Frame) {
    if ($Extraction['pf1_frame'] -cne "Some($Pf1Frame)" -or $Extraction['pf1_status'] -cne 'queued') {
        throw 'Movement extraction lacks the matching queued PF1 frame'
    }
}

function Assert-LiveHoldRelease($Stall, $End, $Completions, $Attempts) {
    if ($null -eq $Completions -or $Completions.Count -ne 1) { throw 'Expected one held render completion' }
    $completion = $Completions[0]
    if ($completion.bevy_frame -cne "$($Stall.bevyFrame)" -or $completion.pf1_frame -cne "$($Stall.pf1Frame)" -or
        $completion.line -le $End.line) { throw 'Held render completion disagrees with hold' }
    if ($Attempts.Count) {
        $first = $Attempts[0].first
        if ($first.stdoutLines.request -le $completion.line -or $first.bevyFrame -lt ($Stall.bevyFrame + 2) -or
            $first.pf1Frame -lt ($Stall.pf1Frame + 2)) { throw 'Candidate preceded held render completion or its successor' }
    }
    $completion.line
}

function Assert-LiveFrameRequest($Request, $Extraction, $Readback) {
    if (!$Request -or $Request.bevy_frame -cne $Readback.bevy_frame -or
        $Request.screen -cne $Readback.screen -or $Request.kind -cne $Readback.kind -or
        $Request.attempt -cnotmatch '\A[1-3]\z' -or $Request.line -ge $Extraction.line) {
        throw 'Readback lacks a matching request before extraction'
    }
}

function Get-LiveVisualEvidence($Context, $Child) {
    $record = $Child.record
    $extraction = 0
    $blank = 0
    $movement = 0
    $readbacks = [Collections.Generic.List[object]]::new()
    $requests = @{}
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $extractedFrames = @{}
    $number = 0
    $logStream = [IO.File]::Open((Join-Path $Context.paths.logs $record.log), 'Open', 'Read', 'ReadWrite')
    $reader = [IO.StreamReader]::new($logStream)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            $number++
            if ($line -cmatch '\Aclient_render_extraction bevy_frame=([0-9]+) screen=(Blank|Movement|Waiting) ') {
                $extraction++
                $id = $Matches[1]
                $first = $seen.Add($id)
                if ($requests.ContainsKey($id)) {
                    # Keep full camera rows only for actual image requests.
                    $extractedFrames[$id] = @{ text=$line; line=$number; duplicate=!$first }
                }
                if ($Matches[2] -ceq 'Blank') { $blank++ }
                if ($Matches[2] -ceq 'Movement') { $movement++ }
            } elseif ($line -cmatch '\Aclient_frame_readback_request kind=(blank|movement|contact) attempt=[1-3] screen=(Blank|Movement) bevy_frame=[0-9]+\z') {
                $request = ConvertFrom-LiveFrameLine $line $number
                $requests.Add($request.bevy_frame, $request)
            } elseif ($line -cmatch '\Aclient_frame_readback kind=(blank|movement|contact) screen=(Blank|Movement) bevy_frame=([0-9]+) confirmed_tick=(None|Some\([0-9]+\)) cue_id=(None|Some\([0-9]+\)) width=([1-9][0-9]*) height=([1-9][0-9]*) path=') {
                $readbacks.Add(@{line=$number; name=$Matches[1]+'.png'; screen=$Matches[2]; frame=$Matches[3];
                    tick=$Matches[4]; cue=$Matches[5]; width=[int]$Matches[6]; height=[int]$Matches[7]; text=$line})
            }
        }
    } finally { $reader.Dispose() }
    $frames = @(foreach ($name in 'blank.png','movement.png','contact.png') {
        $path = Join-Path (Join-Path $Context.paths.testing $record.frameDirectory) $name
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        # UI4 prints the successful output filename. Keep the matching log coordinate,
        # not the full readback text or absolute local path in public-facing evidence.
        $matching = @($readbacks | Where-Object {
            $_.name -ceq $name -and $_.text -cmatch ('[/\\]' + [regex]::Escape($name) + '"$')
        })
        if ($matching.Count -ne 1) { continue }
        $row = $matching[0]
        $sample = $extractedFrames[$row.frame]
        if (!$sample -or $sample.duplicate) { throw "Missing or repeated extraction for $name" }
        $scene = ConvertFrom-LiveFrameLine $sample.text $sample.line
        $readback = ConvertFrom-LiveFrameLine $row.text $row.line
        Assert-LiveFrameRequest $requests[$row.frame] $scene $readback
        $null = Read-LiveFrameScene $scene $readback ([IO.Path]::GetFileNameWithoutExtension($name)) ([IO.Path]::GetFullPath($path))
        @{name=$name; sha256=(Get-FileHash -LiteralPath $path).Hash; logLine=$row.line
          extractionLine=$extractedFrames[$row.frame].line; frame=$row.frame; screen=$row.screen
          tick=$row.tick; cue=$row.cue; width=$row.width; height=$row.height}
    })
    @{extraction=$extraction; blankExtraction=$blank; movementExtraction=$movement; frames=$frames}
}

function Confirm-LiveAuthorityEvidence($Context, $Record) {
    $path = Join-Path $Context.paths.logs $Record.authority
    $stream = [IO.StreamReader]::new($path)
    try {
        $header = ConvertFrom-Json -InputObject $stream.ReadLine() -AsHashtable
        Assert-LiveAuthorityIdentity $header $Context $Record
        $sequence = 0L
        $end = $null
        $admissions = [Collections.Generic.List[object]]::new()
        $retirements = [Collections.Generic.List[object]]::new()
        $lifecycle = [Collections.Generic.List[object]]::new()
        $workerExchanges = [Collections.Generic.List[object]]::new()
        $workerCommits = [Collections.Generic.List[object]]::new()
        $applied = [Collections.Generic.List[object]]::new()
        $offlineCommits = @{}
        $offlineCues = [Collections.Generic.List[object]]::new()
        $offlineWindow = $Context.offlineLocal
        $offlineLateEffect = $null
        $laneExpected = @{}
        $laneSeen = [Collections.Generic.HashSet[long]]::new()
        if ($Context.mode -ceq 'LaneLimit') {
            foreach ($checkpoint in $Context.laneLimit.Checkpoints) {
                $laneExpected[[long]$checkpoint.Tick] = $checkpoint
            }
            if ($laneExpected.Count -ne 6) { throw 'Lane limit needs six distinct authority checkpoints' }
        }
        $fullWorkerEvidence = $Context.mode -eq 'Full'
        if ($fullWorkerEvidence) {
            $workerControls = @($Context.controls | Where-Object name -CEQ 'worker-interrupted')
            $workerEnd = @($Context.phases | Where-Object signal -CEQ 'fresh-worker-control')
        }
        $earlyTicks = @{}
        $earlyCommits = @{}
        $movementCount = 0
        if ($Context.mode -in @('EarlyMovement','Protocol')) {
            foreach ($phase in $Context.phases) {
                if ($phase.signal -cin @('a-baseline','a-entry','a-held-inside','a-exit','b-first-join')) { $earlyTicks[$phase.signal] = $phase.tick }
            }
            if ($earlyTicks.Count -ne 5) { throw 'Early movement lacks five observed recipient ticks' }
        }
        while ($null -ne ($line = $stream.ReadLine())) {
            if ($end) { throw 'Authority capture continued after its footer' }
            $row = ConvertFrom-Json -InputObject $line -AsHashtable
            if ($row.kind -ceq 'end') { $end = $row }
            else {
                $sequence++
                if ($row.sequence -ne $sequence) { throw 'Authority capture sequence contains a gap' }
                if ($row.kind -ceq 'admittedPeer') { $admissions.Add($row) }
                if ($row.kind -ceq 'retiredPeer') { $retirements.Add($row) }
                if ($row.kind -cin @('workerReady','workerLost','workerShutdown')) { $lifecycle.Add($row) }
                if ($offlineWindow -and $row.tick -ge $offlineWindow.holdingTick -and $row.tick -le $offlineWindow.settledTick) {
                    if ($row.kind -ceq 'laneCommit') {
                        $key = [string]$row.tick
                        if ($offlineCommits.ContainsKey($key)) { throw 'Offline local capture contains a duplicate commit tick' }
                        $offlineCommits[$key] = $row
                    }
                    if ($row.kind -ceq 'committedCue') { $offlineCues.Add($row) }
                }
                if ($offlineWindow -and !$offlineLateEffect -and $row.tick -gt $offlineWindow.settledTick -and
                    ($row.kind -ceq 'committedCue' -or ($row.kind -ceq 'laneCommit' -and $row.beforeXMm -ne $row.afterXMm))) {
                    $offlineLateEffect = $row.tick
                }
                if ($laneExpected.Count -and $row.kind -ceq 'laneCommit' -and $laneExpected.ContainsKey([long]$row.tick)) {
                    if (!$laneSeen.Add([long]$row.tick)) { throw 'Lane limit authority checkpoint commit is duplicated' }
                    Assert-LiveLaneLimitCommit $row $laneExpected[[long]$row.tick]
                }
                if ($fullWorkerEvidence) {
                    if ($row.kind -ceq 'appliedLaneInput') { $applied.Add($row) }
                    if ($row.kind -cin @('worker','workerQualification')) { $workerExchanges.Add($row) }
                    if ($row.kind -ceq 'laneCommit' -and $workerControls.Count -eq 1 -and $workerEnd.Count -eq 1 -and
                        $row.tick -ge $workerControls[0].tick -and $row.tick -le $workerEnd[0].tick) { $workerCommits.Add($row) }
                }
                if ($earlyTicks.Count -and $row.kind -ceq 'laneCommit' -and $row.snapshotStatus -ceq 'observed') {
                    if ($row.tick -in $earlyTicks.Values) {
                        $key = [string]$row.tick
                        if ($earlyCommits.ContainsKey($key)) { throw 'Early movement has a duplicate authority checkpoint' }
                        $earlyCommits[$key] = $row
                    }
                    if ($row.tick -gt $earlyTicks['a-baseline'] -and $row.tick -le $earlyTicks['a-exit'] -and
                        $row.requestId -gt 0 -and $row.beforeXMm -ne $row.afterXMm) { $movementCount++ }
                }
            }
        }
        if (!$end -or $end.complete -isnot [bool] -or !$end.complete -or !$sequence -or
            $end.written -ne $sequence -or $end.attempted -ne $sequence -or $end.droppedRecords -ne 0 -or
            $end.incompleteTicks -ne 0 -or $end.workerTelemetryDrops -ne 0 -or !$end.lastTick) {
            throw 'Authority capture footer is missing or incomplete'
        }
        $Context.workerLifecycle = $lifecycle.ToArray()
        if ($fullWorkerEvidence) {
            $Context.workerAuthority = @{
                log=$Record.authority; process=$Record.identity; pid=$Record.pid
                exchanges=$workerExchanges.ToArray(); commits=$workerCommits.ToArray()
            }
        }
        switch ($Context.mode) {
            { $_ -in @('EarlyMovement','Protocol') } {
                Set-LiveSessionAdmissions $Context $admissions @('A','B')
                $a = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ 'A')[0]
                $Context.earlyAuthority = @{
                    log=$Record.authority; commits=$earlyCommits; movementCount=$movementCount
                    playerA=(Get-LiveObservedAdmission $admissions $a.baselineEpoch).player
                }
            }
            H11 {
                Set-LiveSessionAdmissions $Context $admissions @('A')
                if ($admissions.Count -ne 1) { throw 'H11 requires exactly the original A admission' }
            }
            { $_ -cin @('ContactDenial','GameplayZero','GameplayImpaired') } {
                Set-LiveSessionAdmissions $Context $admissions @('A','B')
                if ($admissions.Count -ne 2) { throw 'Selected original collection contains an unexpected admission' }
            }
            OfflineLocal {
                Set-LiveSessionAdmissions $Context $admissions @('A','B')
                if ($admissions.Count -ne 2) { throw 'Offline local capture contains an unexpected admission' }
                $a = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ 'A')[0]
                $Context.offlineLocalPlayerA = (Get-LiveObservedAdmission $admissions $a.baselineEpoch).player
                $Context.offlineLocalCommits = $offlineCommits
                $Context.offlineLocalCues = $offlineCues.ToArray()
                $Context.offlineLocalLateEffect = $offlineLateEffect
            }
            LaneLimit {
                Set-LiveSessionAdmissions $Context $admissions @('A','B')
                if ($admissions.Count -ne 2 -or $laneSeen.Count -ne $laneExpected.Count) {
                    throw 'Lane limit authority capture lacks exactly two admissions and six distinct checkpoint commits'
                }
                $a = $Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ 'A'
                $owner = (Get-LiveObservedAdmission $admissions $a.baselineEpoch).player
                if ($owner -ne [long]$Context.laneLimitClients.holding.owner) {
                    throw 'Lane limit holding owner differs from the observed A admission'
                }
            }
            RejoinVariant { Confirm-LiveVariantAdmissions $Context $admissions }
            default { Set-LiveObservedAdmissions $Context $admissions $retirements $applied }
        }
        @{ lastTick=$end.lastTick; written=$sequence; droppedRecords=$end.droppedRecords }
    } finally { $stream.Dispose() }
}

function Wait-LiveAnchorSource($Context) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 30) {
        Assert-LiveTime $Context
        Find-LiveWorker $Context
        $tick = Get-LiveHostTick $Context
        if ($null -ne $tick -and $Context.workers.Count) {
            if(Test-LiveInnerSelected $Context){
                $original=Get-LiveContactOriginalHostPrefix $Context
                if($original){$Context.ContactDenialRetainedHostAnchor=$original;return [long]$original.LaneCommit.Tick}
            } else { return $tick }
        }
        Start-Sleep -Milliseconds 250
    }
    throw 'Missing real host tick or observed supervised worker'
}
