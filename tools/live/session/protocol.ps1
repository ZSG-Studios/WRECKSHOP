function Read-LiveProtocolClient($Lines) {
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        if (!$line.StartsWith('client_observation ', [StringComparison]::Ordinal)) { continue }
        if ($line -cnotmatch '\Aclient_observation local_us=[0-9]+ epoch=([1-9][0-9]*) tick=([0-9]+) body_id=([1-9][0-9]*) position_mm=\[(-?[0-9]+), (-?[0-9]+), (-?[0-9]+)\] owner=(?:None|Some\(([0-9]+)\)) revision=([0-9]+) contacts=([0-9]+) baseline=(true|false)\z') {
            throw 'Malformed protocol client observation'
        }
        @{
            line=$index+1; epoch=[long]$Matches[1]; tick=[long]$Matches[2]; bodyId=$Matches[3]
            positionMm=@([int]$Matches[4],[int]$Matches[5],[int]$Matches[6]); owner=$Matches[7]
            revision=[long]$Matches[8]; contacts=[long]$Matches[9]; baseline=$Matches[10] -ceq 'true'
        }
    }
}

function Select-LiveProtocolSample($Samples, $Coordinate, $Record) {
    $selected = @($Samples | Where-Object line -EQ $Coordinate.line)
    if ($Coordinate.process -ne $Record.identity -or $Coordinate.log -cne $Record.log -or
        $selected.Count -ne 1 -or $selected[0].tick -ne $Coordinate.tick -or $selected[0].epoch -ne $Coordinate.epoch) {
        throw 'Protocol client coordinate does not match the recorded observation'
    }
    $selected[0]
}

function Test-LiveProtocolSnapshot($Snapshot, $Sample) {
    return ($null -ne $Snapshot -and [string]$Snapshot.bodyId -ceq $Sample.bodyId -and
        ($Snapshot.positionMm -join '|') -ceq ($Sample.positionMm -join '|') -and
        [string]$Snapshot.owner -ceq [string]$Sample.owner -and $Snapshot.revision -eq $Sample.revision -and
        $Snapshot.contacts -eq $Sample.contacts)
}

function Confirm-LiveProtocolEvidence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] $Context,
        $Refusal,
        [Parameter(Mandatory)] [string] $CompatibleSha256,
        [Parameter(Mandatory)] [string] $IncompatibleSha256
    )
    if ($Context.mode -cne 'Protocol' -or $CompatibleSha256 -notmatch '\A[0-9a-f]{64}\z' -or $IncompatibleSha256 -notmatch '\A[0-9a-f]{64}\z' -or
        $CompatibleSha256 -eq $IncompatibleSha256 -or $Context.protocol.imageSha256 -notmatch '\A[0-9a-f]{64}\z' -or
        $Context.protocol.imageSha256 -ne $Context.protocol.expectedImageSha256) {
        throw 'Protocol diagnostic lacks distinct project pins or the reviewed image pin'
    }

    $records = @{}
    $starts = @{}
    $exits = @{}
    $identities = [Collections.Generic.HashSet[long]]::new()
    $pids = [Collections.Generic.HashSet[long]]::new()
    $logs = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $roleAttempts = @{Host=1; A=1; Incompatible=1; B=2}
    foreach ($child in $Context.children) {
        $record = $child.record
        $role = $record.role
        $start = [DateTimeOffset]::MinValue
        $end = [DateTimeOffset]::MinValue
        if ($role -cnotin 'Host','A','Incompatible','B' -or $records.ContainsKey($role) -or $record.attempt -ne $roleAttempts[$role] -or
            $record.identity -le 0 -or $record.pid -le 0 -or !$identities.Add($record.identity) -or !$pids.Add($record.pid) -or
            $record.log -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9._-]*\.log\z' -or !$logs.Add($record.log) -or
            ![DateTimeOffset]::TryParseExact($record.startedAt, 'o', [cultureinfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$start) -or
            ![DateTimeOffset]::TryParseExact($record.exitedAt, 'o', [cultureinfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$end) -or
            $end -le $start -or ($record.exit -isnot [int] -and $record.exit -isnot [long]) -or
            ($role -cne 'Incompatible' -and $record.exit -ne 0)) {
            throw 'Invalid or repeated protocol role process lifecycle'
        }
        $records[$role] = $record
        $starts[$role] = $start
        $exits[$role] = $end
    }
    if ($records.Count -ne 4 -or $starts.Host -ge $starts.A -or $starts.A -ge $starts.Incompatible -or
        $exits.Incompatible -ge $starts.B -or $exits.B -gt $exits.A -or $exits.A -gt $exits.Host) {
        throw 'Protocol role lifecycles do not show continuous Host and A through a separate attempt and fresh B'
    }
    if (!$Refusal -or $Refusal.schemaVersion -ne 1 -or !$Context.identity -or !$Context.runId -or
        $Refusal.runId -cne $Context.runId -or $Context.protocol.candidateProcess -ne $records.Incompatible.identity -or
        $Refusal.sessionId -ne $Context.identity -or $Refusal.hostProcess -ne $records.Host.identity -or
        $Refusal.clientProcess -ne $records.Incompatible.identity -or $Refusal.attempt -ne $records.Incompatible.attempt -or
        $Refusal.reason -cne 'protocol-mismatch' -or $Refusal.evidenceId -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,95}\z' -or
        ($Refusal.tick -isnot [int] -and $Refusal.tick -isnot [long]) -or
        ($Refusal.sequence -isnot [int] -and $Refusal.sequence -isnot [long]) -or $Refusal.tick -le 0 -or $Refusal.sequence -le 0) {
        throw 'Missing or unrelated public Daybreak protocol refusal receipt'
    }

    $stdout = @{}
    $registry = @{}
    foreach ($role in 'Host','A','Incompatible','B') {
        $stdout[$role] = @(Get-Content -LiteralPath (Join-Path $Context.paths.logs $records[$role].log) -ErrorAction Stop)
        $projectLines = @($stdout[$role] | Where-Object { $_.StartsWith('movement_project ', [StringComparison]::Ordinal) })
        $protocolLines = @($stdout[$role] | Where-Object { $_.StartsWith('movement_protocol ', [StringComparison]::Ordinal) })
        $schema = if ($role -ceq 'Incompatible') { 2 } else { 1 }
        $projectHash = if ($role -ceq 'Incompatible') { $IncompatibleSha256 } else { $CompatibleSha256 }
        if ($projectLines.Count -ne 1 -or
            $projectLines[0] -cne "movement_project schema=$schema tick_hz=60 sha256=$($projectHash.ToUpperInvariant())") {
            throw "Protocol project identity differs for $role"
        }
        if ($protocolLines.Count -ne 1 -or $protocolLines[0] -cnotmatch '\Amovement_protocol tick_hz=60 messages=([0-9a-f]{16}) channels=([0-9a-f]{16}) components=([0-9a-f]{16})\z') {
            throw "Missing finalized protocol registry for $role"
        }
        $registry[$role] = @{messages=$Matches[1]; channels=$Matches[2]; components=$Matches[3]}
        if ($protocolLines[0] -cne "movement_protocol tick_hz=60 messages=$($registry.Host.messages) channels=$($registry.Host.channels) components=$($registry.Host.components)") {
            throw "Finalized protocol registry differs for $role"
        }
    }
    if (@($stdout.Incompatible | Where-Object { $_ -cmatch '^client_(?:observation|cue) ' }).Count) {
        throw 'Diagnostic client produced a joined observation or cue'
    }

    $aSamples = @(Read-LiveProtocolClient $stdout.A)
    $bSamples = @(Read-LiveProtocolClient $stdout.B)
    $phase = @($Context.phases | Where-Object signal -CEQ 'b-first-join')
    if ($phase.Count -ne 1 -or $phase[0].role -cne 'B' -or $phase[0].attempt -ne $records.B.attempt) {
        throw 'Missing observed ordinary B first join coordinate'
    }
    $before = Select-LiveProtocolSample $aSamples $Context.protocol.before $records.A
    $after = Select-LiveProtocolSample $aSamples $Context.protocol.after $records.A
    $baseline = Select-LiveProtocolSample $bSamples $phase[0] $records.B
    $aAtBaseline = @($aSamples | Where-Object tick -EQ $baseline.tick)
    if (!$aSamples[0].baseline -or @($aSamples | Where-Object baseline).Count -ne 1 -or
        @($aSamples | Where-Object epoch -NE $before.epoch).Count -or
        $before.baseline -or $after.baseline -or $after.line -le $before.line -or
        $before.tick -ge $Refusal.tick -or $after.tick -le $Refusal.tick -or $baseline.tick -lt $after.tick -or
        !$baseline.baseline -or $baseline.line -ne $bSamples[0].line -or $baseline.epoch -eq $before.epoch -or
        @($bSamples | Where-Object baseline).Count -ne 1 -or @($bSamples | Where-Object epoch -NE $baseline.epoch).Count -or
        $aAtBaseline.Count -ne 1 -or $aAtBaseline[0].line -lt $after.line) {
        throw 'Protocol observation ticks or client epochs do not show advancing A and fresh B'
    }
    for ($index = 0; $index -lt $stdout.B.Count; $index++) {
        $line = $stdout.B[$index]
        if (!$line.StartsWith('client_cue ', [StringComparison]::Ordinal)) { continue }
        if ($line -cnotmatch '\Aclient_cue local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) id=[0-9]+\z' -or
            $index+1 -lt $baseline.line -or [long]$Matches[1] -ne $baseline.epoch -or [long]$Matches[2] -lt $baseline.tick) {
            throw 'Ordinary B observed a historical or malformed cue'
        }
    }

    $authority = $records.Host.authority
    if ($authority -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9._-]*\.authority\.jsonl\z') {
        throw 'Missing protocol authority sidecar name'
    }
    $rows = @([IO.File]::ReadLines((Join-Path $Context.paths.logs $authority)) | ConvertFrom-Json -AsHashtable)
    $header = $rows[0]
    $footer = $rows[-1]
    if ($rows.Count -lt 3 -or $header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or
        $header.runId -ne $Context.identity -or $header.sessionId -ne $Context.identity -or $header.process -ne $records.Host.identity -or
        $footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or $footer.droppedRecords -ne 0 -or
        $footer.incompleteTicks -ne 0 -or $footer.attempted -ne $rows.Count-2 -or $footer.written -ne $rows.Count-2) {
        throw 'Missing complete same-session authority capture for protocol evidence'
    }

    $commits = @{}
    $admitted = [Collections.Generic.List[object]]::new()
    $lastTick = 0
    for ($index = 1; $index -lt $rows.Count-1; $index++) {
        $row = $rows[$index]
        if ($row.sequence -ne $index) { throw 'Authority protocol capture has a sequence gap' }
        if ($row.kind -ceq 'admittedPeer') { $admitted.Add($row) }
        if ($row.kind -cne 'laneCommit') { continue }
        if ($row.tick -ne $lastTick+1 -or $row.snapshotStatus -cne 'observed' -or !$row.snapshot) {
            throw 'Authority protocol capture has a commit gap'
        }
        $lastTick = $row.tick
        $commits[[string]$row.tick] = $row
    }
    if ($footer.lastTick -ne $lastTick -or $rows[-2].kind -cne 'hostStop' -or $rows[-2].tick -ne $lastTick) {
        throw 'Missing final host stop in protocol capture'
    }

    $nativeRefusals = @($rows | Where-Object kind -CEQ 'protocolRefused')
    if ($nativeRefusals.Count -ne 1) { throw 'Missing or duplicate native protocol refusal observation' }
    $nativeRefusal = $nativeRefusals[0]
    if (($nativeRefusal.sequence -isnot [int] -and $nativeRefusal.sequence -isnot [long]) -or
        ($nativeRefusal.tick -isnot [int] -and $nativeRefusal.tick -isnot [long]) -or
        $nativeRefusal.sequence -ne $Refusal.sequence -or $nativeRefusal.tick -ne $Refusal.tick -or
        $nativeRefusal.reason -cne $Refusal.reason -or $nativeRefusal.evidenceId -cne $Refusal.evidenceId) {
        throw 'Native protocol refusal does not match the public receipt'
    }
    if ($nativeRefusal.expectedProjectSha256 -cne $CompatibleSha256.ToUpperInvariant() -or
        $nativeRefusal.observedProjectSha256 -cne $IncompatibleSha256.ToUpperInvariant()) {
        throw 'Native protocol refusal project identities differ from the schema pins'
    }

    $admissionA = @($admitted | Where-Object epoch -EQ $before.epoch)
    $admissionB = @($admitted | Where-Object epoch -EQ $baseline.epoch)
    if ($admitted.Count -ne 2 -or $admissionA.Count -ne 1 -or $admissionB.Count -ne 1 -or
        $admissionA[0].peer -le 0 -or $admissionB[0].peer -le 0 -or $admissionA[0].peer -eq $admissionB[0].peer -or
        $admissionA[0].sequence -ge $Refusal.sequence -or $admissionB[0].sequence -le $Refusal.sequence) {
        throw 'Protocol authority capture has an unobserved join or mismatched ordinary recipient'
    }
    foreach ($binding in @(
        @{sample=$before; recipient=$admissionA[0]}, @{sample=$after; recipient=$admissionA[0]},
        @{sample=$aAtBaseline[0]; recipient=$admissionA[0]}, @{sample=$baseline; recipient=$admissionB[0]}
    )) {
        $sample = $binding.sample
        $recipient = $binding.recipient
        $commit = $commits[[string]$sample.tick]
        $publication = @($rows | Where-Object {
            $_.kind -ceq 'publishState' -and $_.epoch -eq $sample.epoch -and $_.peer -eq $recipient.peer -and $_.tick -eq $sample.tick
        })
        if ($sample.bodyId -cne $before.bodyId -or !(Test-LiveProtocolSnapshot $commit.snapshot $sample) -or
            $publication.Count -ne 1 -or $publication[0].sequence -le $recipient.sequence -or
            !(Test-LiveProtocolSnapshot $publication[0].state $sample)) {
            throw 'Protocol host commit or recipient publication disagrees with the client sample'
        }
    }
    $beforeCommit = $commits[[string]$before.tick]
    $afterCommit = $commits[[string]$after.tick]
    if ($beforeCommit.sequence -ge $Refusal.sequence -or $afterCommit.sequence -le $Refusal.sequence) {
        throw 'Public refusal is outside the observed authority commit bracket'
    }

    [ordered]@{
        schemaVersion=1; mode='Protocol'; runId=$Context.runId; sessionId=$Context.identity
        project=@{compatibleSha256=$CompatibleSha256.ToUpperInvariant(); incompatibleSha256=$IncompatibleSha256.ToUpperInvariant()}
        diagnosticImageSha256=$Context.protocol.imageSha256.ToUpperInvariant(); registry=$registry
        processes=@{Host=$records.Host.identity; A=$records.A.identity; Incompatible=$records.Incompatible.identity; B=$records.B.identity}
        refusal=@{evidenceId=$Refusal.evidenceId; sequence=$Refusal.sequence; tick=$Refusal.tick; reason=$Refusal.reason}
        before=@{tick=$before.tick; epoch=$before.epoch; authoritySequence=$beforeCommit.sequence; clientLine=$before.line}
        after=@{tick=$after.tick; epoch=$after.epoch; authoritySequence=$afterCommit.sequence; clientLine=$after.line}
        firstBaseline=@{tick=$baseline.tick; epoch=$baseline.epoch; authoritySequence=$commits[[string]$baseline.tick].sequence
            clientLine=$baseline.line; continuingClientLine=$aAtBaseline[0].line}
    }
}
