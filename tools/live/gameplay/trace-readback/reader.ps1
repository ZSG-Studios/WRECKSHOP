#Requires -Version 7.2
$rp21Pins = [ordered]@{
    '../trace-inputs/reader.ps1' = '5684439FE39639FBA8E07435C5E248D6CA82D3092C831413FFFB1F4300651F13'
    '../worker-observations/projection.ps1' = 'BD1AF2210AC9643F21EE335D84E074BAA15596705B9F7CA5EC2F10589725E9C6'
    '../../trace.ps1' = '1BED353FA6BDC82D7815218E771216FA985F98053275DB4781929C9D75A09E08'
    '../../observations.ps1' = 'FE24F17E700CD878E8B72CCFA8F829B93ABD660F05A9FC47786802A2B2972A13'
}
foreach ($path in $rp21Pins.Keys) {
    if ((Get-FileHash -LiteralPath (Join-Path $PSScriptRoot $path) -ErrorAction Stop).Hash -cne $rp21Pins[$path]) {
        throw "RP38 reader dependency changed: $path"
    }
}
. "$PSScriptRoot/../trace-inputs/reader.ps1"
. "$PSScriptRoot/../worker-observations/projection.ps1"

function Get-RP35ScoredClient($Client, [long] $SegmentAnchorTick) {
    # The ordinary setup Take predates the five authored Right offers. Keep its line
    # position but do not pass it to the scored-offer parser.
    $scored = $Client.Clone()
    $scored.Lines = [string[]]$Client.Lines.Clone()
    $setupSequence = $null
    $setupOutcomeObserved = $false
    $setupTarget = $SegmentAnchorTick-782
    $priorTick = $null
    for ($i=0; $i -lt $scored.Lines.Count; $i++) {
        $line = $scored.Lines[$i]
        if ($null -eq $setupSequence -and $line -cmatch '\Aclient_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) ') {
            if ([long]$Matches[1] -ne $Client.Epoch) { throw 'Unexpected setup confirmation epoch' }
            $priorTick = [long]$Matches[2]
        }
        if ($line -cmatch '\Aclient_input local_us=[0-9]+ epoch=([0-9]+) sequence=([0-9]+) confirmed_tick=([0-9]+) target_tick=([0-9]+) action=take\z') {
            if ($null -ne $setupSequence -or [long]$Matches[1] -ne $Client.Epoch -or
                [long]$Matches[2] -ne 1 -or [long]$Matches[3] -ne $priorTick -or
                [long]$Matches[3] -lt $setupTarget-6 -or
                [long]$Matches[4] -ne $setupTarget -or [long]$Matches[3] -ge $setupTarget) {
                throw 'Unexpected setup Take in scored A source'
            }
            $setupSequence = [long]$Matches[2]
            $scored.Lines[$i] = ''
        } elseif ($null -ne $setupSequence -and
            $line -cmatch '\Aclient_outcome local_us=[0-9]+ epoch=([0-9]+) sequence=([0-9]+) settled_through=([0-9]+) tick=([0-9]+) request_id=[0-9]+ refusal=(.*)\z' -and
            [long]$Matches[1] -eq $Client.Epoch -and [long]$Matches[2] -eq $setupSequence) {
            if ([long]$Matches[3] -lt $setupSequence -or [long]$Matches[4] -ne $setupTarget -or $Matches[5] -cne 'None') {
                throw 'Setup Take lacks successful on-target settlement'
            }
            if ($setupOutcomeObserved) { throw 'Repeated ordinary setup Take outcome' }
            $setupOutcomeObserved = $true
            $scored.Lines[$i] = ''
        }
    }
    if (!$setupOutcomeObserved) { throw 'Missing setup Take or outcome' }
    $scored
}

function Assert-RP35TrialSources($Rows) {
    $arrivals = @{}
    $occurrences = [Collections.Generic.HashSet[long]]::new()
    $formations = @{}
    foreach ($row in $Rows) {
        foreach ($field in 'formationRef','occurrenceRef') {
            Assert-ObservationNumber $row[$field] "trial $field" 1
        }
        if ($row.eventKind -ceq 'rawArrival') {
            Assert-ObservationNumber $row.arrivalOrdinal 'raw arrival ordinal' 1
            if ($row.provenance -cne 'observed' -or $row.arrivalKind -cnotin 'original','retry' -or
                $arrivals.ContainsKey([long]$row.arrivalOrdinal) -or !$occurrences.Add($row.occurrenceRef)) {
                throw 'Unavailable, duplicate or relabeled raw trial occurrence'
            }
            $arrivals[[long]$row.arrivalOrdinal] = $row
            if ($row.arrivalKind -ceq 'original') {
                if ($formations.ContainsKey($row.event) -or $row.formationRef -in $formations.Values) {
                    throw 'Original trial formation reused'
                }
                $formations[$row.event] = $row.formationRef
            }
            continue
        }
        $ordinal = if ($row.eventKind -ceq 'retryDisposition') { $row.arrivalOrdinal } else { $row.originalArrivalOrdinal }
        $source = $arrivals[[long]$ordinal]
        $kind = if ($row.eventKind -ceq 'retryDisposition') { 'retry' } else { 'original' }
        if (!$source -or $source.arrivalKind -cne $kind -or $source.formationRef -ne $row.formationRef -or
            $source.occurrenceRef -ne $row.occurrenceRef -or $source.event -ne $row.event) {
            throw 'Trial row lost its actual source formation or occurrence'
        }
        if ($row.eventKind -ceq 'retryDisposition') {
            $original = $arrivals[[long]$row.originalArrivalOrdinal]
            if (!$original -or $original.arrivalKind -cne 'original' -or $original.formationRef -ne $source.formationRef) {
                throw 'Retry lacks its original formation'
            }
        }
    }
}

function Join-RP21NativeCollect($Readback, [object[]] $TrialRows, [long[]] $CallbackInventory,
    [string] $Leg, $ClientA, [long] $FinalTick) {
    $groups = $Readback.Authority
    $expected = if ($Leg -ceq 'zero') { 5 } else { 6 }
    foreach ($name in 'Intake','Queue','CollectEvidence','Dispositions','NativeCollect') {
        if ($groups[$name].Count -ne $expected) { throw "Wrong genuine $name count" }
    }
    if ($CallbackInventory.Count -ne $expected -or
        ($groups.NativeCollect.sequence -join '|') -cne ($CallbackInventory -join '|')) {
        throw 'Independent native Collect inventory differs'
    }
    $dispositionsByOrdinal = @{}
    $previousTerminal = $null
    foreach ($terminal in $groups.Dispositions) {
        $ordinal = $terminal.Ordinal
        if (($ordinal -isnot [int] -and $ordinal -isnot [long]) -or
            $ordinal -lt 0 -or $ordinal -ge $expected -or $dispositionsByOrdinal.ContainsKey([long]$ordinal)) {
            throw 'Invalid or duplicate terminal release ordinal'
        }
        if ($previousTerminal -and ($terminal.SourceSequence -le $previousTerminal.SourceSequence -or
            $terminal.Tick -lt $previousTerminal.Tick)) {
            throw 'Terminal disposition observation order differs from the journal'
        }
        $dispositionsByOrdinal[[long]$ordinal] = $terminal
        $previousTerminal = $terminal
    }
    $used = [Collections.Generic.HashSet[long]]::new()
    $collections = [Collections.Generic.List[object]]::new()
    $callbacks = [Collections.Generic.List[object]]::new()
    $priorApplication = $null
    $priorCollectOrdinal = 0L
    for ($i=0; $i -lt $expected; $i++) {
        $release,$queue,$collect = foreach ($name in 'Intake','Queue','CollectEvidence') {
            $groups[$name][$i]
        }
        if (!$dispositionsByOrdinal.ContainsKey([long]$i)) { throw "Missing terminal disposition for release $i" }
        $disposition = $dispositionsByOrdinal[[long]$i]
        $observed = @($TrialRows | Where-Object sequence -EQ $collect.SourceSequence)
        if ($observed.Count -ne 1 -or ($observed[0].callbackRef -isnot [int] -and $observed[0].callbackRef -isnot [long]) -or
            $observed[0].callbackRef -lt 1) { throw "Missing exact native callbackRef for release $i" }
        $ref = $observed[0].callbackRef
        if (!$used.Add($ref)) { throw 'Native callbackRef reused across releases' }
        $native = @($groups.NativeCollect | Where-Object sequence -EQ $ref)
        if ($native.Count -ne 1) { throw 'callbackRef does not identify one native Collect row' }
        $native = $native[0]
        $event = $observed[0]
        Assert-ObservationNumber $native.collectOrdinal 'ordinary Collect ordinal' 1
        Assert-ObservationNumber $event.applicationOrder 'application callback order' 1
        if ($native.collectOrdinal -le $priorCollectOrdinal -or $native.player -ne $ClientA.Player -or
            $native.action -cne 'right' -or $event.provenance -cne 'observed' -or
            $event.sequence -ne $native.sequence + 1 -or $event.applicationTick -ne $native.collectedTick) {
            throw 'Native and application Collect do not form the actual paired observation'
        }
        if ((!$priorApplication -and ($event.priorCallbackStatus -cne 'noneObserved' -or
                $null -ne $event.priorCallbackApplicationOrder)) -or
            ($priorApplication -and ($event.priorCallbackStatus -cne 'observed' -or
                $event.priorCallbackApplicationOrder -ne $priorApplication -or $event.applicationOrder -le $priorApplication))) {
            throw 'Application Collect lacks its actual preceding callback'
        }
        $priorApplication = $event.applicationOrder
        $priorCollectOrdinal = $native.collectOrdinal
        $recordedRelease = @($TrialRows | Where-Object sequence -EQ $release.SourceSequence)
        if ($recordedRelease.Count -ne 1 -or $event.actualReleaseTick -ne $release.Tick -or
            $event.availableTick -ne $recordedRelease[0].availableTick -or
            $event.originalArrivalOrdinal -ne $recordedRelease[0].originalArrivalOrdinal -or
            $event.sourceTick -ne $recordedRelease[0].sourceTick) {
            throw 'Application Collect changed the original release coordinates'
        }
        $raw = @($TrialRows | Where-Object sequence -EQ $release.RawRef)
        $decision = @($groups.Decisions | Where-Object SourceSlotRef -EQ $release.SourceSlotRef)
        if ($raw.Count -ne 1 -or !$raw[0].arrivalOrdinal -or $decision.Count -ne 1 -or
            $decision[0].Lost -cne $false -or $decision[0].SourceSequence -ge $release.SourceSequence) {
            throw "Release $i lacks its genuine retained source decision"
        }
        foreach ($candidate in $queue,$collect,$disposition) {
            foreach ($field in 'Ordinal','Copy','Event','Player','Epoch','Sequence','Target','RawRef','SourceSlotRef','PlannedTick') {
                if ($candidate[$field] -cne $release[$field]) { throw "Release $i changed $field between boundaries" }
            }
        }
        if ($release.Ordinal -ne $i -or $queue.IntakeRef -ne $release.SourceSequence -or
            $collect.QueueRef -ne $queue.SourceSequence -or $disposition.QueueRef -ne $queue.SourceSequence -or
            $queue.SourceSequence -le $release.SourceSequence -or $ref -le $queue.SourceSequence -or
            $ref -ge $collect.SourceSequence -or $collect.SourceSequence -ge $disposition.SourceSequence) {
            throw "Release $i has invalid callback chronology"
        }
        if ($native.peer -ne $ClientA.Peer -or $collect.Peer -ne $native.peer -or
            $native.epoch -ne $collect.Epoch -or $native.inputSequence -ne $collect.Sequence -or
            $native.targetTick -ne $collect.Target -or $native.collectedTick -ne $collect.Tick) {
            throw "Native callback key or actual tick differs for release $i"
        }
        if ($release.Tick -ne $release.PlannedTick -or $queue.Tick -ne $release.Tick -or
            $collect.Tick -lt $queue.Tick -or $collect.Tick -gt $release.Target -or
            $disposition.Tick -lt $collect.Tick -or $disposition.Tick -gt $FinalTick) {
            throw "Release $i has an out-of-window observed boundary"
        }
        if ($native.sequence -ne $CallbackInventory[$i]) { throw 'Native callback order differs from recorded release order' }
        foreach ($candidate in $release,$queue,$collect,$disposition) {
            $candidate.ArrivalOrdinal = $raw[0].arrivalOrdinal
            $candidate.DecisionRef = $decision[0].SourceSequence
        }
        $collect.CallbackRef = $native.sequence
        $disposition.CallbackRef = $native.sequence
        $disposition.CollectRef = $collect.SourceSequence
        $collections.Add($collect)
        $callbacks.Add(@{SourceSequence=$native.sequence; Tick=$native.collectedTick; Peer=$native.peer
            Player=$ClientA.Player; Epoch=$native.epoch; Sequence=$native.inputSequence; Target=$native.targetTick})
    }
    @{Collected=$collections.ToArray(); HostInputCollected=$callbacks.ToArray()}
}

function Assert-RP21FinalViews($Readback, [long] $Anchor) {
    if ($Anchor -lt 5 -or $Anchor -gt [long]::MaxValue - 57) { throw 'Invalid segment T' }
    $final = $Anchor + 57
    $sources = [ordered]@{Host=$Readback.Authority.Authority; A=$Readback.ClientA.Views; B=$Readback.ClientB.Views}
    foreach ($role in @($sources.Keys)) {
        $window = @($sources[$role] | Where-Object { $_.Tick -ge $Anchor -and $_.Tick -le $final })
        if ($window.Count -ne 58) { throw "$role missing or duplicated observations through T+57" }
        for ($i=0; $i -lt 58; $i++) {
            if ($window[$i].Tick -ne $Anchor+$i) { throw "$role tick gap or reordering through T+57" }
        }
        $sources[$role] = $window
    }
    for ($i=0; $i -lt 58; $i++) {
        foreach ($role in 'A','B') {
            foreach ($field in 'Body','X','Y','Z','Owner','Revision','Contacts') {
                if ($sources[$role][$i][$field] -cne $sources.Host[$i][$field]) {
                    throw "$role differs from Host in $field at tick $($Anchor+$i)"
                }
            }
        }
    }
    $sources
}

function Read-RP21GameplayLeg {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('zero','impaired')][string] $Leg,
        [Parameter(Mandatory)][long] $SegmentAnchorTick,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Identity,
        [Parameter(Mandatory)][object[]] $AuthorityCapture,
        [Parameter(Mandatory)][hashtable] $ClientA,
        [Parameter(Mandatory)][hashtable] $ClientB,
        [Parameter(Mandatory)][object[]] $WorkerStreams,
        [Parameter(Mandatory)][long[]] $CallbackInventory,
        [Parameter(Mandatory)][System.Collections.IDictionary] $EligibilityByTarget
    )
    if ($SegmentAnchorTick -lt 5 -or $SegmentAnchorTick -gt [long]::MaxValue-57) { throw 'Invalid segment T' }
    $final = $SegmentAnchorTick + 57
    foreach ($field in 'Run','Session','Host','Worker') {
        Assert-ObservationNumber $Identity[$field] "supplemental trial identity $field" 1
    }
    $header = $AuthorityCapture[0]
    $footer = $AuthorityCapture[-1]
    if ($AuthorityCapture.Count -lt 3 -or $header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or
        $header.runId -ne $Identity.Run -or $header.sessionId -ne $Identity.Session -or $header.process -ne $Identity.Host -or
        $footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.droppedRecords -ne 0 -or $footer.incompleteTicks -ne 0 -or $footer.workerTelemetryDrops -ne 0 -or
        $footer.lastTick -lt $final -or $footer.written -ne ($AuthorityCapture.Count-2) -or $footer.attempted -ne $footer.written) {
        throw 'Host capture identity, count or closure is incomplete'
    }
    $rows = @($AuthorityCapture[1..($AuthorityCapture.Count-2)])
    if ($rows[-1].kind -cne 'hostStop' -or $rows[-1].tick -ne $footer.lastTick -or
        $null -eq $rows[-1].debt -or $rows[-1].debt -ne 0 -or
        $null -eq $rows[-1].appExitCode -or $rows[-1].appExitCode -ne 0) {
        throw 'Host did not record actual clean closure'
    }
    foreach ($field in 'sessionClosed','endpointStopped','workerAtAppExit','workerShutdown') {
        if ($rows[-1][$field] -isnot [bool] -or !$rows[-1][$field]) { throw 'Incomplete authority stop state' }
    }
    for ($i=0; $i -lt $rows.Count; $i++) {
        if ($rows[$i].sequence -ne $i+1) { throw 'Authority source sequence gap, duplicate or reordering' }
    }

    $roles = @($Identity.Host,$Identity.Worker,$ClientA.Process,$ClientB.Process)
    if ($roles -contains $null -or @($roles | Where-Object { $_ -le 0 }).Count -or
        @($roles | Sort-Object -Unique).Count -ne 4 -or
        $ClientA.Peer -eq $ClientB.Peer -or $ClientA.Player -eq $ClientB.Player -or $ClientA.Epoch -eq $ClientB.Epoch) {
        throw 'Official role identities are missing or aliased'
    }
    if ($WorkerStreams.Count -ne 1 -or $WorkerStreams[0].process -ne $Identity.Worker -or
        $WorkerStreams[0].Complete -isnot [bool] -or !$WorkerStreams[0].Complete -or
        $WorkerStreams[0].Dropped -ne 0 -or $WorkerStreams[0].Exit -ne 0) {
        throw 'Independent owned worker stream lacks clean closure'
    }
    foreach ($client in $ClientA,$ClientB) {
        foreach ($field in 'Run','Session','Process','Peer','Player','Epoch') {
            Assert-ObservationNumber $client[$field] "supplemental recipient $field" 1
        }
        $admission = @($rows | Where-Object {
            $_.kind -ceq 'admittedPeer' -and $_.peer -eq $client.Peer -and $_.epoch -eq $client.Epoch -and $_.player -eq $client.Player
        })
        if ($client.Run -ne $Identity.Run -or $client.Session -ne $Identity.Session -or $client.Exit -ne 0 -or
            $client.Complete -isnot [bool] -or !$client.Complete -or $client.Dropped -ne 0 -or $admission.Count -ne 1 -or
            $admission[0].tick -ge $SegmentAnchorTick-4) {
            throw 'Client identity, fresh admission or capture closure is missing'
        }
    }

    $trial = @($rows | Where-Object kind -CEQ 'gameplayTrial')
    if (@($trial | Where-Object Peer -NE $ClientA.Peer).Count) {
        throw 'Trial source rows disagree with the admitted A peer'
    }
    $window = @($rows | Where-Object {
        $_.kind -ceq 'gameplayTrial' -or
        ($_.kind -ceq 'host_input_collected' -and $_.collectedTick -ge $SegmentAnchorTick -and $_.collectedTick -le $final) -or
        ($_.kind -cnotin 'admittedPeer','retiredPeer','host_input_collected' -and $_.tick -ge $SegmentAnchorTick -and $_.tick -le $final)
    })
    Assert-RP35TrialSources $trial
    $scoredA = Get-RP35ScoredClient $ClientA $SegmentAnchorTick
    $readback = Read-RP20GameplayRows $Leg $window $scoredA $ClientB $EligibilityByTarget
    $paired = Join-RP21NativeCollect $readback $trial $CallbackInventory $Leg $ClientA $final
    $views = Assert-RP21FinalViews $readback $SegmentAnchorTick
    foreach ($groupName in 'RawArrivals','SourceSlots','Decisions','RetryDispositions') {
        foreach ($projected in $readback.Authority[$groupName]) {
            $native = @($trial | Where-Object sequence -EQ $projected.SourceSequence)
            if ($native.Count -ne 1) { throw "Missing native sequence for $groupName" }
            switch -CaseSensitive ($groupName) {
                'RawArrivals' { $projected.ArrivalOrdinal = $native[0].arrivalOrdinal }
                'SourceSlots' { $projected.ArrivalOrdinal = $native[0].originalArrivalOrdinal }
                'Decisions' { $projected.ArrivalOrdinal = $native[0].originalArrivalOrdinal }
                'RetryDispositions' {
                    $projected.ArrivalOrdinal = $native[0].arrivalOrdinal
                    $projected.OriginalArrivalOrdinal = $native[0].originalArrivalOrdinal
                }
            }
        }
    }

    $worker = Join-EV27WorkerObservations -AuthorityRows $rows -HostProcess $Identity.Host -WorkerStreams $WorkerStreams
    $projectedReplies = ConvertFrom-RP20EV27Replies $worker
    foreach ($reply in $projectedReplies.WorkerReplies) {
        $link = @($worker.completions | Where-Object {
            $_.workerProcess -eq $reply.WorkerProcess -and $_.completion.sequence -eq $reply.SourceSequence
        })
        if ($link.Count -ne 1) { throw 'Worker ordinal lacks one EV27 completion' }
        $reply.ContactAck = $link[0].workerReplyValues.contactAck
    }
    $acks = @($projectedReplies.CueAcknowledgements | Where-Object {$_.Tick -ge $SegmentAnchorTick -and $_.Tick -le $final})
    foreach ($ack in $acks) {
        $source = @($worker.validatedWorkerReplies | Where-Object sourceSequence -EQ $ack.SourceSequence)
        if ($source.Count -ne 1) { throw 'Cue acknowledgement lacks one validated EV27 source row' }
        $ack.Direction = $source[0].direction
        $ack.ContactAck = $source[0].contactAck
    }
    $cue = $readback.Authority.HostCues
    $cueOffset = if ($Leg -ceq 'impaired') { 17 } else { 16 }
    if ($acks.Count -eq 1 -and $acks[0].Tick -ne $SegmentAnchorTick+$cueOffset) {
        throw 'Acknowledged cue differs from the fixed leg tick'
    }
    if ($Leg -ceq 'impaired' -and $acks.Count -eq 1) {
        $neutral = @($projectedReplies.WorkerReplies | Where-Object Tick -EQ $acks[0].Tick)
        if ($neutral.Count -ne 1 -or $neutral[0].Direction -ne 0 -or $neutral[0].ContactAck -ne 1 -or
            $acks[0].Direction -ne 0 -or $acks[0].ContactAck -cne $true) {
            throw 'Impaired cue lacks independent worker and validated neutral acknowledgement'
        }
    }
    if ($acks.Count -ne 1 -or $cue.Count -ne 1 -or $cue[0].id -ne $acks[0].Cue -or $cue[0].tick -ne $acks[0].Tick -or
        $cue[0].sequence -le $acks[0].SourceSequence) { throw 'Missing independent acknowledgement and ordered authority cue lineage' }
    $begin = @($views.Host | Where-Object { $_.Tick -eq $acks[0].BeginTick -and $_.Began -ceq $true -and $_.Body -eq $acks[0].Body })
    if ($begin.Count -ne 1 -or $begin[0].SourceSequence -ge $acks[0].SourceSequence) {
        throw 'Validated cue lacks its prior physical begin'
    }
    $hostCue = @{SourceSequence=$cue[0].sequence; Tick=$cue[0].tick; Cue=$cue[0].id; Body=$acks[0].Body}
    $recipientCues = @{}
    foreach ($role in 'A','B') {
        $client = if ($role -ceq 'A') {$ClientA} else {$ClientB}
        $from = if ($role -ceq 'A') {$readback.ClientA} else {$readback.ClientB}
        $publish = @($readback.Authority.PublishCues | Where-Object { $_.peer -eq $client.Peer -and $_.epoch -eq $client.Epoch })
        if ($publish.Count -ne 1 -or $publish[0].id -ne $hostCue.Cue -or $publish[0].tick -ne $hostCue.Tick -or
            $publish[0].sequence -le $hostCue.SourceSequence -or $from.Cues.Count -ne 1 -or
            $from.Cues[0].Cue -ne $hostCue.Cue -or $from.Cues[0].Tick -ne $hostCue.Tick) {
            throw "$role missing independently published and observed cue"
        }
        $recipientCues[$role] = $from.Cues[0] + @{Body=$hostCue.Body}
    }
    $readback.Missing = @($readback.Missing | Where-Object {
        $_ -cnotin @('Independent per-occurrence link from SV23 Collect to host_input_collected is not supplied',
            'Independent worker reply projection and cue body lineage must be bound separately')
    })
    @{
        ReadyForComparison=$false
        Scope='public-row-projection-only'; Leg=$Leg; FinalTick=$final
        Readback=$readback; Collected=$paired.Collected; HostInputCollected=$paired.HostInputCollected
        Coverage=$views; WorkerReplies=@($projectedReplies.WorkerReplies | Where-Object {$_.Tick -ge $SegmentAnchorTick -and $_.Tick -le $final})
        CueAcknowledgements=$acks; HostCues=@($hostCue); CuesA=@($recipientCues.A); CuesB=@($recipientCues.B)
    }
}
