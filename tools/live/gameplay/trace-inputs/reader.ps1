#Requires -Version 7.2

function Read-RP20ClientRows([string[]] $Lines, [long] $Player, [long] $Epoch, $Eligibility) {
    $confirmations = [Collections.Generic.List[object]]::new()
    $offers = [Collections.Generic.List[object]]::new()
    $outcomes = [Collections.Generic.List[object]]::new()
    $views = [Collections.Generic.List[object]]::new()
    $cues = [Collections.Generic.List[object]]::new()
    $prior = $null
    for ($index=0; $index -lt $Lines.Count; $index++) {
        $ordinal = $index + 1
        $line = $Lines[$index]
        switch -CaseSensitive -Regex ($line) {
            '^client_observation local_us=\d+ epoch=(\d+) tick=(\d+) body_id=(\d+) position_mm=\[(-?\d+), (-?\d+), (-?\d+)\] owner=(?:None|Some\((\d+)\)) revision=(\d+) contacts=(\d+) baseline=(?:true|false)$' {
                if ([long]$Matches[1] -ne $Epoch) { throw 'Client view has an unexpected epoch' }
                $prior = @{SourceSequence=$ordinal; Player=$Player; Epoch=$Epoch; Tick=[long]$Matches[2]}
                $confirmations.Add($prior)
                $views.Add(@{SourceSequence=$ordinal; Epoch=$Epoch; Tick=$prior.Tick; Body=[long]$Matches[3]
                    X=[int]$Matches[4]; Y=[int]$Matches[5]; Z=[int]$Matches[6]; Owner=if ($Matches[7]) {[long]$Matches[7]}
                    Revision=[long]$Matches[8]; Contacts=[int]$Matches[9]})
                continue
            }
            '^client_input local_us=\d+ epoch=(\d+) sequence=(\d+) confirmed_tick=(\d+) target_tick=(\d+) action=(\w+)$' {
                $target = [long]$Matches[4]
                if ($null -eq $Eligibility[$target]) { throw "Client offer has no pinned script row at target $target" }
                if ([long]$Matches[1] -ne $Epoch -or !$prior -or $prior.Tick -ne [long]$Matches[3]) {
                    throw 'Client offer lacks its actual prior confirmation'
                }
                if ($Matches[5] -cne 'right') { throw 'Unexpected scored client action' }
                $offers.Add(@{SourceSequence=$ordinal; Player=$Player; Epoch=$Epoch; Sequence=[long]$Matches[2]
                    ConfirmedTick=$prior.Tick; ConfirmationRef=$prior.SourceSequence; Target=$target
                    EligibleFrom=$Eligibility[$target]; Direction=1})
                continue
            }
            '^client_outcome local_us=\d+ epoch=(\d+) sequence=(\d+) settled_through=(\d+) tick=(\d+) request_id=(\d+) refusal=(.*)$' {
                if ([long]$Matches[1] -ne $Epoch) { throw 'Client outcome has an unexpected epoch' }
                $outcomes.Add(@{SourceSequence=$ordinal; Epoch=$Epoch; Sequence=[long]$Matches[2]; SettledThrough=[long]$Matches[3]
                    Tick=[long]$Matches[4]; Request=[long]$Matches[5]; Refusal=if ($Matches[6] -cne 'None') {$Matches[6]}})
                continue
            }
            '^client_cue local_us=\d+ epoch=(\d+) tick=(\d+) id=(\d+)$' {
                if ([long]$Matches[1] -ne $Epoch) { throw 'Client cue has an unexpected epoch' }
                $cues.Add(@{SourceSequence=$ordinal; Epoch=$Epoch; Tick=[long]$Matches[2]; Cue=[long]$Matches[3]})
                continue
            }
            '^client_(observation|input|outcome|cue) ' { throw "Malformed public client observation at line $ordinal" }
        }
    }

    @{Confirmations=$confirmations.ToArray(); Offers=$offers.ToArray(); Outcomes=$outcomes.ToArray()
        Views=$views.ToArray(); Cues=$cues.ToArray()}
}

function Read-RP20GameplayRows {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('zero','impaired')][string] $Leg,
        [Parameter(Mandatory)][object[]] $AuthorityRows,
        [Parameter(Mandatory)][hashtable] $ClientA,
        [Parameter(Mandatory)][hashtable] $ClientB,
        [Parameter(Mandatory)][System.Collections.IDictionary] $EligibilityByTarget
    )

    $a = Read-RP20ClientRows $ClientA.Lines $ClientA.Player $ClientA.Epoch $EligibilityByTarget
    $b = Read-RP20ClientRows $ClientB.Lines $ClientB.Player $ClientB.Epoch @{}
    $groups = [ordered]@{}
    foreach ($name in 'RawArrivals','SourceSlots','Decisions','RetryDispositions','Intake','Queue','Dispositions','CollectEvidence','NativeCollect','Authority','HostExchanges','ValidatedReplies','HostCues','PublishCues') {
        $groups[$name] = [Collections.Generic.List[object]]::new()
    }
    $arrivals = @{}
    $slots = @{}
    $releases = @{}
    $queue = @{}
    $collect = @{}
    $missing = [Collections.Generic.List[string]]::new()
    $last = 0L
    foreach ($row in $AuthorityRows) {
        if (($row.sequence -isnot [int] -and $row.sequence -isnot [long]) -or $row.sequence -le $last) {
            throw 'Authority source sequences are missing, duplicated or reordered'
        }
        $last = [long]$row.sequence
        switch -CaseSensitive ($row.kind) {
            'host_input_collected' { $groups.NativeCollect.Add($row) }
            'validatedWorkerReply' { $groups.ValidatedReplies.Add($row) }
            'worker' {
                $groups.HostExchanges.Add(@{SourceSequence=$last; Tick=$row.tick; Request=$row.requestId; Incarnation=$row.incarnation
                    ReturnedRequest=$row.returnedRequestId; ReturnedIncarnation=$row.returnedIncarnation; Outcome=$row.outcome})
            }
            'laneCommit' {
                if ($row.snapshotStatus -cne 'observed' -or $row.snapshot.positionMm.Count -ne 3) {
                    throw 'Authority lane sample has no observed snapshot'
                }
                $groups.Authority.Add(@{SourceSequence=$last; Tick=$row.tick; Body=$row.snapshot.bodyId; Owner=$row.snapshot.owner
                    X=$row.snapshot.positionMm[0]; Y=$row.snapshot.positionMm[1]; Z=$row.snapshot.positionMm[2]
                    Revision=$row.snapshot.revision; Contacts=$row.snapshot.contacts; BeforeX=$row.beforeXMm
                    Began=$row.began; Request=$row.requestId; CommittedDirection=$row.committedDirection})
            }
            'committedCue' { $groups.HostCues.Add($row) }
            'publishCue' { $groups.PublishCues.Add($row) }
            'gameplayTrial' {
                if ($row.leg -cne $Leg -or $row.action -cne 'right' -or $row.player -ne $ClientA.Player -or $row.epoch -ne $ClientA.Epoch) {
                    throw 'Trial row has a different leg or ordinary action identity'
                }
                $key = @{SourceSequence=$last; Event=$row.event; Player=$row.player; Epoch=$row.epoch
                    Sequence=$row.inputSequence; Target=$row.targetTick; Direction=1}
                if ($row.eventKind -ceq 'rawArrival') {
                    $offer = @($a.Offers | Where-Object { $_.Sequence -eq $row.inputSequence -and $_.Target -eq $row.targetTick })
                    if ($offer.Count -ne 1 -or !$row.arrivalOrdinal -or $arrivals.ContainsKey($row.arrivalOrdinal)) {
                        throw 'Raw arrival has no unique offer or arrival ordinal'
                    }
                    $key += @{Tick=$row.arrivalTick; OfferRef=$offer[0].SourceSequence; Kind=$row.arrivalKind}
                    if ($offer[0].ContainsKey('Event') -and $offer[0].Event -ne $row.event) {
                        throw 'Raw arrival relabels the same ordinary offer'
                    }
                    $offer[0].Event = $row.event
                    $arrivals[$row.arrivalOrdinal] = $key
                    $groups.RawArrivals.Add($key)
                    continue
                }

                $original = $arrivals[$row.originalArrivalOrdinal]
                if (!$original -or $original.Kind -cne 'original' -or $original.Event -ne $key.Event -or
                    $original.Sequence -ne $key.Sequence -or $original.Target -ne $key.Target) {
                    throw 'Trial row lacks its observed original'
                }
                $key.RawRef = $original.SourceSequence
                if ($row.eventKind -ceq 'sourceSlot') {
                    if ($slots.ContainsKey($row.originalArrivalOrdinal)) { throw 'Duplicate observed source slot' }
                    $key.Tick = $row.sourceTick
                    $slots[$row.originalArrivalOrdinal] = $key
                    $groups.SourceSlots.Add($key)
                    continue
                }
                if ($row.eventKind -ceq 'retryDisposition') {
                    $retry = $arrivals[$row.arrivalOrdinal]
                    if (!$retry -or $retry.Kind -cne 'retry' -or $retry.Event -ne $key.Event -or
                        $retry.Sequence -ne $key.Sequence -or $retry.Target -ne $key.Target) { throw 'Retry disposition lacks a distinct raw retry' }
                    $key.OriginalRawRef = $key.RawRef
                    $key.RawRef = $retry.SourceSequence
                    $groups.RetryDispositions.Add($key + @{Tick=$row.dispositionTick; Disposition=$row.disposition})
                    continue
                }

                $slot = $slots[$row.originalArrivalOrdinal]
                if (!$slot -or $slot.Tick -ne $row.sourceTick) { throw 'Trial row lacks its observed source slot' }
                $key.SourceSlotRef = $slot.SourceSequence
                if ($row.eventKind -ceq 'decision') {
                    $groups.Decisions.Add($key + @{Tick=$row.decisionTick; Lost=$row.dropped})
                    continue
                }
                $ordinal = $row.releaseOrdinal
                if (($ordinal -isnot [int] -and $ordinal -isnot [long]) -or $ordinal -lt 0) {
                    throw 'Trial row lacks an actual release ordinal'
                }
                $key += @{Ordinal=$ordinal; Copy=$row.copy; InputKind='scheduled'; PlannedTick=$row.plannedReleaseTick}
                if ($row.eventKind -ceq 'scheduledRelease') {
                    if ($releases.ContainsKey($ordinal)) { throw 'Duplicate scheduled release ordinal' }
                    $key.Tick = $row.actualReleaseTick
                    $releases[$ordinal] = $key
                    $groups.Intake.Add($key)
                    continue
                }

                $release = $releases[$ordinal]
                if (!$release -or $release.RawRef -ne $key.RawRef -or $release.Copy -ne $key.Copy -or
                    $release.PlannedTick -ne $key.PlannedTick) { throw 'Trial row lacks its observed release occurrence' }
                $key.IntakeRef = $release.SourceSequence
                if ($row.eventKind -ceq 'queued') {
                    if ($queue.ContainsKey($ordinal)) { throw 'Duplicate queue occurrence' }
                    $queue[$ordinal] = $key + @{Tick=$row.queueTick; LastCollected=$row.lastCollectedTick}
                    $groups.Queue.Add($queue[$ordinal])
                    continue
                }
                if (!$queue.ContainsKey($ordinal)) { throw 'Trial row precedes its observed queue occurrence' }
                $key.QueueRef = $queue[$ordinal].SourceSequence
                switch -CaseSensitive ($row.eventKind) {
                    'collected' {
                        if ($collect.ContainsKey($ordinal)) { throw 'Duplicate collected occurrence' }
                        $collect[$ordinal] = $key + @{Tick=$row.collectedTick; Peer=$row.peer}
                        $groups.CollectEvidence.Add($collect[$ordinal])
                    }
                    'queueDisposition' { $groups.Dispositions.Add($key + @{Tick=$row.dispositionTick; Disposition=$row.disposition}) }
                    default { throw 'Unknown public trial observation kind' }
                }
            }
        }
    }

    foreach ($name in @($groups.Keys)) { $groups[$name] = $groups[$name].ToArray() }
    foreach ($name in 'RawArrivals','SourceSlots','Decisions','Intake','Queue','Dispositions','CollectEvidence','Authority','HostExchanges','ValidatedReplies','HostCues','PublishCues') {
        if (!$groups[$name].Count) { $missing.Add("Missing public $name observations") }
    }
    foreach ($release in $groups.Intake) {
        $ordinal = $release.Ordinal
        if (!$queue.ContainsKey($ordinal)) { $missing.Add("Missing queue occurrence for release $ordinal") }
        if (!$collect.ContainsKey($ordinal)) { $missing.Add("Missing Collect occurrence for release $ordinal") }
        if (@($groups.Dispositions | Where-Object Ordinal -EQ $ordinal).Count -ne 1) {
            $missing.Add("Missing or repeated terminal disposition for release $ordinal")
        }
    }
    foreach ($retry in @($groups.RawArrivals | Where-Object Kind -CEQ 'retry')) {
        if (@($groups.RetryDispositions | Where-Object RawRef -EQ $retry.SourceSequence).Count -ne 1) {
            $missing.Add("Missing or repeated ordinary retry disposition for authority row $($retry.SourceSequence)")
        }
    }
    $missing.Add('Independent per-occurrence link from SV23 Collect to host_input_collected is not supplied')
    $missing.Add('Independent worker reply projection and cue body lineage must be bound separately')
    @{
        ReadyForComparison=$false; Missing=$missing.ToArray(); Authority=$groups; ClientA=$a; ClientB=$b
    }
}

function ConvertFrom-RP20EV27Replies([Parameter(Mandatory)] $Projection) {
    $replies = foreach ($link in $Projection.completions) {
        $completion = $link.completion
        $values = $link.workerReplyValues
        if ($completion.outcome -ceq 'reply' -and !$values) {
            throw 'Independent worker reply lacks public reply words'
        }
        @{
            SourceSequence=$completion.sequence; Tick=$completion.requestTick; Request=[long]$completion.requestId
            Incarnation=$completion.incarnation; Outcome=$completion.outcome; Direction=$values.direction
            WorkerProcess=$link.workerProcess
        }
    }
    $acks = foreach ($decision in $Projection.validatedWorkerReplies) {
        if ($decision.contactAck -and $decision.contact) {
            @{
                SourceSequence=$decision.sourceSequence; Tick=$decision.tick; Request=$decision.requestId
                Incarnation=$decision.incarnation; Outcome='acknowledged'; Body=$decision.contact.bodyId
                BeginTick=$decision.contact.beginTick; Cue=$decision.contact.cueId
            }
        }
    }
    @{WorkerReplies=@($replies); CueAcknowledgements=@($acks)}
}
