#Requires -Version 7.2
. (Join-Path $PSScriptRoot '../../trace.ps1')

function Join-EV27WorkerObservations {
    [CmdletBinding()]
    param([object[]] $AuthorityRows, [long] $HostProcess, [object[]] $WorkerStreams)

    Assert-ObservationNumber $HostProcess 'EV27 authority process' 1
    Assert-ObservationSequence $AuthorityRows $AuthorityRows.Count $AuthorityRows.Count 0
    $links = [ordered]@{}
    $decisions = [ordered]@{}
    $contacts = [Collections.Generic.HashSet[long]]::new()
    foreach ($row in $AuthorityRows) {
        switch -CaseSensitive ($row.kind) {
            'worker' {
                foreach ($field in 'tick','requestTick','requestId','incarnation') {
                    Assert-ObservationNumber $row[$field] "EV27 exchange $field" 1
                }
                $key = "$($row.incarnation)/$($row.requestId)"
                if ($links.Contains($key) -or $row.outcome -cnotin 'reply','fault','expired','busy','unavailable') {
                    throw 'EV27 duplicate exchange or unknown host transport outcome'
                }
                foreach ($field in 'workerPid','returnedRequestId','returnedIncarnation') {
                    if ($row.outcome -ceq 'reply' -or $null -ne $row[$field]) {
                        Assert-ObservationNumber $row[$field] "EV27 exchange $field" 1
                    }
                }
                if ($row.outcome -ceq 'reply' -and ($row.returnedRequestId -ne $row.requestId -or
                    $row.returnedIncarnation -ne $row.incarnation)) {
                    throw 'EV27 host reply envelope mismatch'
                }
                if ($row.outcome -cne 'reply' -and
                    ($null -ne $row.returnedRequestId -or $null -ne $row.returnedIncarnation)) {
                    throw 'EV27 host nonreply carries a returned identity'
                }
                $links[$key] = [ordered]@{
                    key=$key; hostProcess=$HostProcess; exchange=$row; completion=$null
                    workerProcess=$null; workerReplyValues=$null; validatedWorkerReply=$null
                    disposition=$null
                }
            }
            'validatedWorkerReply' {
                $decision = Read-ObservedValidatedWorkerReply $row ([string]$HostProcess)
                $key = "$($decision.incarnation)/$($decision.requestId)"
                $link = $links[$key]
                if (!$link -or $link.exchange.outcome -cne 'reply' -or $link.exchange.tick -ne $decision.tick -or
                    $link.exchange.requestTick -ne $decision.tick) {
                    throw 'EV27 validation has no preceding same-tick host reply'
                }
                if ($decisions.Contains($key) -or ($decision.contact -and !$contacts.Add($decision.contact.cueId))) {
                    throw 'EV27 duplicate validation or contact cue lineage'
                }
                $decisions[$key] = $decision
                $link.validatedWorkerReply = $decision
            }
        }
    }

    $reports = [Collections.Generic.List[object]]::new()
    $processes = [Collections.Generic.HashSet[long]]::new()
    $incarnations = [Collections.Generic.HashSet[long]]::new()
    foreach ($stream in $WorkerStreams) {
        foreach ($field in 'process','pid','incarnation') {
            Assert-ObservationNumber $stream[$field] "EV27 worker stream $field" 1
        }
        if ($stream.process -eq $HostProcess -or !$processes.Add($stream.process) -or !$incarnations.Add($stream.incarnation)) {
            throw 'EV27 worker stream identity or incarnation reused'
        }
        Assert-ObservationSequence $stream.rows $stream.rows.Count $stream.rows.Count 0
        foreach ($row in $stream.rows) {
            Assert-ObservationNumber $row.requestTick 'EV27 worker request tick' 1
            $key = "$($stream.incarnation)/$($row.requestId)"
            $link = $links[$key]
            if ($row.kind -cne 'worker_completion' -or $row.schemaVersion -ne 1 -or
                $row.pid -ne $stream.pid -or $row.incarnation -ne $stream.incarnation -or
                $row.requestId -isnot [string] -or $row.requestId -cnotmatch '\A[1-9][0-9]*\z' -or
                !$link -or $link.completion -or $link.exchange.workerPid -ne $stream.pid -or
                $link.exchange.requestTick -ne $row.requestTick) {
                throw 'EV27 same-request worker completion correlation mismatch'
            }
            Assert-ObservationNumber $row.pid 'EV27 completion PID' 1
            Assert-ObservationNumber $row.incarnation 'EV27 completion incarnation' 1
            Assert-ObservationId $row.outcome 'EV27 worker completion outcome'
            $values = Read-ObservedWorkerReplyValues $row ([string]$stream.process)
            if ($row.outcome -ceq 'reply' -and !$values) {
                throw 'EV27 worker reply lacks observed reply words'
            }
            $link.workerProcess = $stream.process
            $link.completion = $row
            $link.workerReplyValues = $values
            $reports.Add($link)
        }
    }

    foreach ($link in $links.Values) {
        $decision = $link.validatedWorkerReply
        $values = $link.workerReplyValues
        if ($link.exchange.outcome -ceq 'reply' -and $link.completion.outcome -cne 'reply') {
            throw 'EV27 host reply lacks its independent worker reply'
        }
        if ($decision -and ($decision.direction -ne $values.direction -or [int]$decision.contactAck -ne $values.contactAck)) {
            throw 'EV27 independent reply words disagree with validation'
        }
        $link.disposition = if ($decision) { 'validated' } elseif ($link.exchange.outcome -ceq 'reply') {
            'host-reply-without-observed-validation'
        } else {
            'host-no-reply'
        }
    }
    [ordered]@{
        exchanges=@($links.Values)
        completions=$reports.ToArray()
        validatedWorkerReplies=@($decisions.Values)
    }
}

function Compare-EV27OfflineLocalProjection($Base, [object[]] $AuthorityRows, $Projection) {
    if ($Base.scope -cne 'OfflineLocal' -or $Base.result -cne 'pass') {
        throw 'EV27 needs a passing EV21 OfflineLocal baseline'
    }
    $anchor = $Base.anchor
    $lane = @{}
    foreach ($row in $AuthorityRows) {
        if ($row.kind -ceq 'laneCommit') { $lane[[string]$row.tick] = $row }
    }
    $movement = @{}
    foreach ($effect in $Base.movement) { $movement[[string]$effect.offset] = $effect }
    $nonmotion = @{}
    foreach ($effect in $Base.neutral) { $nonmotion[[string]$effect.offset] = $effect }
    $start = $anchor + 184
    $end = $Base.finalHostTick
    $ack = $null
    $acceptedNeutral = [Collections.Generic.List[object]]::new()
    $moves = [Collections.Generic.List[object]]::new()
    foreach ($link in $Projection.exchanges) {
        $exchange = $link.exchange
        if ($exchange.tick -lt $start -or $exchange.tick -gt $end) { continue }
        $offset = $exchange.tick - $anchor
        $commit = $lane[[string]$exchange.tick]
        $decision = $link.validatedWorkerReply
        $values = $link.workerReplyValues
        $isMovement = $offset -in 812..816
        $baseEffect = if ($isMovement) { $movement[[string]$offset] } else { $nonmotion[[string]$offset] }
        if (!$decision -or !$commit -or !$baseEffect -or $baseEffect.requestId -ne $exchange.requestId -or
            $baseEffect.exchangeSequence -ne $exchange.sequence -or $baseEffect.workerSequence -ne $values.sourceSequence -or
            $baseEffect.authoritySequence -ne $commit.sequence -or $exchange.sequence -ge $commit.sequence -or
            $commit.sequence -ge $decision.sourceSequence) {
            throw "EV27 missing or mismatched validated ordering at +$offset"
        }
        if (!$isMovement -and ($baseEffect.kind -cne 'worker-reply-without-lane-effect' -or
            !$commit.Contains('requestId') -or !$commit.Contains('committedDirection') -or
            $null -ne $commit.requestId -or $null -ne $commit.committedDirection)) {
            throw "EV27 neutral validation has no matching null lane effect at +$offset"
        }
        $direction = [int]$isMovement
        if ($decision.direction -ne $direction -or ($isMovement -and
            ($commit.committedDirection -ne $direction -or $commit.requestId -ne $decision.requestId))) {
            throw "EV27 validated direction differs at +$offset"
        }
        if ($decision.contactAck -ne ($offset -eq 816) -or ($decision.contactAck -and !$decision.contact)) {
            throw "EV27 observed contact acknowledgement or lineage differs at +$offset"
        }
        if ($decision.contactAck) { $ack = $decision }
        $effect = [ordered]@{
            offset=$offset; requestId=$exchange.requestId; hostExchangeSequence=$exchange.sequence
            laneSequence=$commit.sequence; workerProcess=$values.process; workerSequence=$values.sourceSequence
            validationSequence=$decision.sourceSequence; direction=$decision.direction
            returnedSteps=$values.steps; returnedHits=$values.hits; contactAck=$decision.contactAck
        }
        if ($isMovement) { $moves.Add($effect) } else { $acceptedNeutral.Add($effect) }
    }
    if (($moves.offset -join '|') -cne '812|813|814|815|816') { throw 'EV27 needs five ordered validated movement replies' }
    foreach ($offset in 817,850) {
        $effect = @($acceptedNeutral | Where-Object offset -EQ $offset)
        if ($effect.Count -ne 1) { throw "EV27 missing independently validated neutral at +$offset" }
    }

    $physical = @($AuthorityRows | Where-Object { $_.kind -ceq 'laneCommit' -and $_.began -ceq $true })
    $cues = @($AuthorityRows | Where-Object kind -CEQ 'committedCue')
    $published = @($AuthorityRows | Where-Object kind -CEQ 'publishCue')
    if (!$ack -or $physical.Count -ne 1 -or $physical[0].began -isnot [bool] -or
        $physical[0].tick -ne $anchor+815 -or $physical[0].sequence -ge $ack.sourceSequence -or
        $physical[0].snapshotStatus -cne 'observed' -or $physical[0].snapshot.bodyId -ne $ack.contact.bodyId -or
        $lane[[string]$ack.tick].snapshot.bodyId -ne $ack.contact.bodyId -or
        $ack.contact.beginTick -ne $physical[0].tick -or $cues.Count -ne 1 -or
        $cues[0].id -ne $ack.contact.cueId -or $cues[0].tick -ne $ack.tick -or
        $Base.cue.id -ne $cues[0].id -or $Base.cue.tick -ne $cues[0].tick -or $published.Count -ne 2) {
        throw 'EV27 physical begin, accepted lineage and committed cue do not agree'
    }
    foreach ($row in $published) {
        if ($row.id -ne $cues[0].id -or $row.tick -ne $cues[0].tick -or
            $row.sequence -le $cues[0].sequence -or $row.sequence -le $ack.sourceSequence) {
            throw 'EV27 published cue lacks ordered accepted lineage and committed cue'
        }
    }
    [ordered]@{
        result='pass'; movement=$moves.ToArray(); acceptedNeutral=$acceptedNeutral.ToArray()
        noExchange=@($Base.neutral | Where-Object kind -CEQ 'no-exchange')
        contact=[ordered]@{
            bodyId=$ack.contact.bodyId; beginTick=$physical[0].tick; beginSequence=$physical[0].sequence
            validationSequence=$ack.sourceSequence; cueTick=$cues[0].tick; cueId=$cues[0].id
            cueSequence=$cues[0].sequence; publicationSequences=@($published.sequence)
        }
    }
}
