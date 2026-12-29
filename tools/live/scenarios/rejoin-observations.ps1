#Requires -Version 7.2

function Get-LiveRejoinUniqueRow([object[]]$Rows, [string]$Label) {
    if ($Rows.Count -ne 1) { throw "Missing or ambiguous rejoin $Label" }
    $Rows[0]
}

function Test-LiveRejoinInteger($Value) {
    $Value -is [int] -or $Value -is [long]
}

function Assert-LiveRejoinMaterializedPlan($Registry, $Plan, [string]$ProofId, [long]$Anchor) {
    $steps = $Registry.Variants[$ProofId].Steps
    if ($Plan.ProofId -cne $ProofId -or $Plan.AnchorTick -ne $Anchor -or
        $Plan.TimeoutSeconds -ne 10 -or $Registry.TimeoutSeconds -ne 10 -or
        $Plan.Steps.Count -ne $steps.Count) { throw 'Rejoin plan identity differs' }
    for ($i = 0; $i -lt $steps.Count; $i++) {
        $expected = $steps[$i]
        $actual = $Plan.Steps[$i]
        foreach ($field in 'Action','Role','Signal','Mode','Player','Attempt','After') {
            if ($actual[$field] -cne $expected[$field]) { throw "Rejoin plan step $i differs: $field" }
        }
        if ($expected.Action -ceq 'Wait') {
            $kind = switch -CaseSensitive ($expected.Signal) {
                'host-ready' { 'HostReady' }
                'replacement-first-baseline' { 'FirstBaseline' }
                'replacement-retired-old-peer-before-timeout' { 'ReplacementInsideTimeout' }
                'overlap-retired-old-generation' { 'ConcurrentReplacement' }
                default { 'ConfirmedTick' }
            }
            if ($actual.Kind -cne $kind) { throw "Rejoin plan step $i differs: Kind" }
        }
        foreach ($field in 'Tick','By','Before') {
            $key = @{Tick='Tick'; By='ByTick'; Before='BeforeTick'}[$field]
            $tick = if ($expected.ContainsKey($field)) { Get-LiveScenarioTick $Anchor $expected[$field] }
            if ($actual[$key] -ne $tick -or ($null -ne $tick -and !(Test-LiveRejoinInteger $actual[$key]))) {
                throw "Rejoin plan step $i differs: $key"
            }
        }
    }
}

function Assert-LiveRejoinState($State) {
    if ($State -isnot [Collections.IDictionary] -or
        [string]$State.bodyId -cnotmatch '\A[1-9][0-9]*\z' -or
        $State.positionMm.Count -ne 3 -or
        !$State.Contains('owner') -or
        ($null -ne $State.owner -and $State.owner -cne '' -and [string]$State.owner -cnotmatch '\A[1-9][0-9]*\z')) {
        throw 'Malformed rejoin body or owner state'
    }
    foreach ($value in $State.positionMm) {
        if (!(Test-LiveRejoinInteger $value)) { throw 'Malformed rejoin position' }
    }
    foreach ($key in 'revision','contacts') {
        if (!(Test-LiveRejoinInteger $State[$key]) -or $State[$key] -lt 0) { throw "Malformed rejoin $key" }
    }
}

function Get-LiveRejoinMatchedState($Commits, $Publications, $Recipient, $Admission, [long]$Tick) {
    $commit = $Commits[[string]$Tick]
    $publication = $Publications["$($Admission.peer)/$($Admission.epoch)/$Tick"]
    $client = $Recipient.snapshots[[string]$Tick]
    # State publication and lane capture have separate readers in the Host schedule.
    if (!$commit -or !$publication -or !$client -or
        $client.tick -ne $Tick -or $client.epoch -ne $Admission.epoch -or
        !(Test-LiveNativePositiveInteger $client.line) -or $client.baseline -isnot [bool]) {
        throw "Missing rejoin commit, publication or recipient match at tick $Tick"
    }
    $state = $commit.snapshot
    Assert-LiveRejoinState $state
    foreach ($observed in $publication.state,$client) {
        Assert-LiveRejoinState $observed
        if ([string]$state.bodyId -cne [string]$observed.bodyId -or
            [string]($state.owner ?? '') -cne [string]($observed.owner ?? '') -or
            $state.revision -ne $observed.revision -or $state.contacts -ne $observed.contacts -or
            ($state.positionMm -join '|') -cne ($observed.positionMm -join '|')) {
            throw "Rejoin recipient or publication state differs at tick $Tick"
        }
    }
    @{ State=$state; Commit=$commit; Publication=$publication; Client=$client }
}

function Get-LiveRejoinInputOffers($Registry, $ProofId, $Role, $Anchor, $Recipient, $Admission, [switch]$AllowRetiredOfferAbsent) {
    $expected = @(Get-LiveRejoinVariantInput $Registry $ProofId $Role $Anchor)
    $inputs = $Recipient.inputs
    if ($inputs -isnot [array] -or ($inputs.Count -ne $expected.Count -and
        (!$AllowRetiredOfferAbsent -or $inputs.Count -ne $expected.Count-1))) {
        throw "Rejoin $Role input inventory differs"
    }
    $offers = @{}
    $previous = 0
    $line = $Recipient.baseline.line
    for ($i = 0; $i -lt $inputs.Count; $i++) {
        $offer = $inputs[$i]
        foreach ($key in 'epoch','sequence','confirmedTick','targetTick','line') {
            if (!(Test-LiveNativePositiveInteger $offer[$key])) { throw "Untyped rejoin $Role input $key" }
        }
        $send, $target, $action = $expected[$i].Split(' ')
        $confirmed = $Recipient.snapshots[[string]$offer.confirmedTick]
        if ($offer.epoch -ne $Admission.epoch -or $offer.sequence -le $previous -or $offer.line -le $line -or
            $offer.targetTick -ne [long]$target -or $offer.action -cne $action -or
            $offer.confirmedTick -lt [long]$send -or $offer.confirmedTick -ge $offer.targetTick -or
            !$confirmed -or $confirmed.epoch -ne $Admission.epoch -or $confirmed.line -ge $offer.line) {
            throw "Rejoin $Role input does not match confirmed scripted action $target"
        }
        $offers[[string]$target] = $offer
        $previous = $offer.sequence
        $line = $offer.line
    }
    $offers
}

function Get-LiveRejoinAppliedEffect($EffectRows, $Collected, $Commit, $Admission, $Offer, [string]$Action) {
    $effect = Get-LiveRejoinUniqueRow @($EffectRows | Where-Object { $_.tick -eq $Commit.tick }) "applied $Action at tick $($Commit.tick)"
    foreach ($key in 'peer','epoch','player','inputSequence','targetTick','tick','collectOrdinal','collectedRef','commitRef','bodyId') {
        if (!(Test-LiveNativePositiveInteger $effect[$key])) { throw "Missing typed applied effect $key" }
    }
    $collection = $Collected[[string]$effect.collectedRef]
    if ($collection) {
        foreach ($key in 'peer','player','epoch','inputSequence','targetTick','collectedTick','collectOrdinal') {
            if (!(Test-LiveNativePositiveInteger $collection[$key])) {
                throw "Missing typed original Host Collect $key"
            }
        }
    }
    if (!$Offer -or !$collection -or $effect.peer -ne $Admission.peer -or $effect.epoch -ne $Admission.epoch -or
        $effect.player -ne $Admission.player -or $effect.action -cne $Action -or $effect.inputSequence -ne $Offer.sequence -or
        $effect.targetTick -ne $Offer.targetTick -or $effect.tick -ne $Offer.targetTick -or
        $effect.bodyId -ne $Commit.snapshot.bodyId -or $effect.commitRef -ne $Commit.sequence -or $Commit.sequence -ge $effect.sequence -or
        $collection.sequence -ge $Commit.sequence -or
        $collection.peer -ne $effect.peer -or $collection.epoch -ne $effect.epoch -or
        $collection.inputSequence -ne $effect.inputSequence -or $collection.targetTick -ne $effect.targetTick -or
        $collection.player -ne $effect.player -or $collection.action -cne $effect.action -or
        $collection.collectOrdinal -ne $effect.collectOrdinal -or
        $collection.collectedTick -gt $effect.tick) {
        throw "Applied rejoin $Action lacks the original input, collection or commit link"
    }
    if ($Action -ceq 'take' -and (!$effect.Contains('beforeOwner') -or $null -ne $effect.beforeOwner -or $null -ne $effect.requestId -or
        !(Test-LiveNativePositiveInteger $effect.afterOwner) -or $effect.afterOwner -ne $Admission.player -or
        $effect.afterOwner -ne $Commit.snapshot.owner -or !(Test-LiveRejoinInteger $effect.beforeRevision) -or
        !(Test-LiveRejoinInteger $effect.afterRevision) -or $effect.beforeRevision -lt 0 -or
        $effect.afterRevision -le $effect.beforeRevision -or $effect.afterRevision -ne $Commit.snapshot.revision)) {
        throw 'Applied take lacks the observed owner and revision transition'
    }
    if ($Action -ceq 'right' -and (!(Test-LiveNativePositiveInteger $effect.requestId) -or
        !(Test-LiveRejoinInteger $effect.beforeXMm) -or !(Test-LiveRejoinInteger $effect.afterXMm) -or
        $effect.beforeXMm -ne $Commit.beforeXMm -or $effect.afterXMm -ne $Commit.afterXMm -or
        !(Test-LiveNativePositiveInteger $Commit.requestId) -or $effect.requestId -ne $Commit.requestId -or
        !(Test-LiveRejoinInteger $Commit.committedDirection) -or $Commit.committedDirection -ne 1)) {
        throw 'Applied rejoin motion request differs from its original Host commit'
    }
    @{ Effect=$effect; Collection=$collection; Offer=$Offer; Commit=$Commit }
}

function Get-LiveRejoinContactOrigin($Rows, $Commits, $Cue, $Body, $OldTick, $HostProcess) {
    # The server queues a physical begin and acknowledges it in a later reply.
    $reply = Get-LiveRejoinUniqueRow @($Rows | Where-Object {
        $_.kind -ceq 'validatedWorkerReply' -and $_.contact.cueId -eq $Cue.id
    }) 'original contact acknowledgement'
    $ack = Read-ObservedValidatedWorkerReply $reply ([string]$HostProcess)
    $begin = $Commits[[string]$ack.contact.beginTick]
    if (!(Test-LiveNativePositiveInteger $Cue.tick) -or !$ack.contactAck -or !$ack.contact -or
        $ack.contact.bodyId -ne $Body -or $ack.contact.cueId -ne $Cue.id -or $ack.tick -ne $Cue.tick -or
        $ack.contact.beginTick -lt $OldTick -or $ack.contact.beginTick -ge $Cue.tick -or
        !$begin -or $begin.began -isnot [bool] -or !$begin.began -or $begin.snapshot.bodyId -ne $Body -or
        $begin.sequence -ge $ack.sourceSequence -or $ack.sourceSequence -ge $Cue.sequence) {
        throw 'Original rejoin cue lacks its earlier physical begin and validated acknowledgement'
    }
    @{ ContactCommit=$begin.sequence; Acknowledgement=$ack.sourceSequence }
}

function ConvertTo-LiveRejoinObservation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProofId,
        [Parameter(Mandatory)][hashtable]$Registry,
        [Parameter(Mandatory)][Collections.IDictionary]$Plan,
        [Parameter(Mandatory)][Collections.IDictionary]$Identity,
        [Parameter(Mandatory)][Collections.IDictionary]$Journal,
        [Parameter(Mandatory)][Collections.IDictionary]$Recipients,
        [Parameter(Mandatory)][Collections.IDictionary]$Origins
    )

    if ($ProofId -cnotin 'crash-rejoin-inside-timeout','concurrent-same-player' -or
        $Registry.Variants.Keys -cnotcontains $ProofId -or $Identity.RunId -isnot [string] -or !$Identity.RunId -or
        $Identity.AuthorityJournalSha256 -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Unexpected rejoin evidence identity' }
    foreach ($key in 'SessionId','HostProcess','BOriginal','BReplacement','AnchorTick') {
        if (!(Test-LiveNativePositiveInteger $Identity[$key])) { throw "Missing typed rejoin identity $key" }
    }
    if (@($Identity.HostProcess,$Identity.BOriginal,$Identity.BReplacement | Sort-Object -Unique).Count -ne 3 -or
        $Recipients.Count -ne 2) { throw 'Unexpected rejoin role inventory' }
    foreach ($role in 'BOriginal','BReplacement') {
        if ($Recipients[$role].Process -ne $Identity[$role] -or !$Recipients[$role].baseline) { throw "Missing pinned rejoin $role stream" }
    }

    $anchor = $Identity.AnchorTick
    Assert-LiveRejoinMaterializedPlan $Registry $Plan $ProofId $anchor
    $holdTick = Get-LiveScenarioTick $anchor 94
    $baselineDeadline = Get-LiveScenarioTick $anchor 210
    $takeTick = Get-LiveScenarioTick $anchor 220
    $motionTick = Get-LiveScenarioTick $anchor 240
    $finalTick = Get-LiveScenarioTick $anchor 254

    $header = $Journal.Header
    $footer = $Journal.Footer
    $rows = $Journal.Rows
    if ($header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or
        $header.runId -ne $Identity.SessionId -or $header.sessionId -ne $Identity.SessionId -or
        $header.process -ne $Identity.HostProcess -or !$rows.Count -or
        $footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.attempted -ne $rows.Count -or $footer.written -ne $rows.Count -or
        $footer.lastTick -lt $finalTick -or $rows[-1].kind -cne 'hostStop' -or
        $rows[-1].tick -ne $footer.lastTick -or $rows[-1].appExitCode -ne 0) {
        throw 'Missing complete pinned rejoin Host journal'
    }
    foreach ($key in 'droppedRecords','incompleteTicks','workerTelemetryDrops') {
        if (!(Test-LiveRejoinInteger $footer[$key]) -or $footer[$key] -ne 0) { throw "Rejoin Host loss or unknown $key" }
    }

    $commits = @{}
    $publications = @{}
    $collected = @{}
    $collectOrdinals = [Collections.Generic.HashSet[long]]::new()
    $effects = [Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $row = $rows[$i]
        if (!(Test-LiveNativePositiveInteger $row.sequence) -or $row.sequence -ne $i+1) { throw 'Invalid rejoin Host source ordinal' }
        switch -CaseSensitive ($row.kind) {
            laneCommit {
                $key = [string]$row.tick
                if (!(Test-LiveNativePositiveInteger $row.tick) -or $commits.ContainsKey($key) -or $row.snapshotStatus -cne 'observed') {
                    throw 'Invalid or duplicate rejoin lane commit'
                }
                $commits[$key] = $row
            }
            publishState {
                foreach ($key in 'peer','epoch','tick') {
                    if (!(Test-LiveNativePositiveInteger $row[$key])) { throw "Invalid rejoin publication $key" }
                }
                $key = "$($row.peer)/$($row.epoch)/$($row.tick)"
                if ($publications.ContainsKey($key)) { throw 'Duplicate rejoin state publication' }
                $publications[$key] = $row
            }
            host_input_collected {
                if ($null -ne $row.collectOrdinal -and
                    (!(Test-LiveNativePositiveInteger $row.collectOrdinal) -or !$collectOrdinals.Add($row.collectOrdinal))) {
                    throw 'Invalid or duplicate original Host Collect ordinal'
                }
                $collected[[string]$row.sequence] = $row
            }
            appliedLaneInput { $effects.Add($row) }
        }
    }

    $original = $Recipients.BOriginal
    $replacement = $Recipients.BReplacement
    $oldEpoch = $original.baseline.epoch
    $newEpoch = $replacement.baseline.epoch
    $old = Get-LiveRejoinUniqueRow @($rows | Where-Object { $_.kind -ceq 'admittedPeer' -and $_.epoch -eq $oldEpoch }) 'original admission'
    $new = Get-LiveRejoinUniqueRow @($rows | Where-Object { $_.kind -ceq 'admittedPeer' -and $_.epoch -eq $newEpoch }) 'replacement admission'
    $retired = Get-LiveRejoinUniqueRow @($rows | Where-Object { $_.kind -ceq 'retiredPeer' -and $_.epoch -eq $oldEpoch }) 'original retirement'
    foreach ($row in $old,$new,$retired) {
        foreach ($key in 'peer','epoch','player','tick','elapsedNs') {
            if (!(Test-LiveNativePositiveInteger $row[$key])) { throw "Missing typed rejoin lifecycle $key" }
        }
    }
    if (@($rows | Where-Object kind -CEQ admittedPeer).Count -ne 2 -or
        $old.peer -eq $new.peer -or $old.player -ne $new.player -or $old.epoch -ge $new.epoch -or
        $retired.peer -ne $old.peer -or $retired.player -ne $old.player -or $retired.reason -cne 'replacement' -or
        $old.sequence -ge $retired.sequence -or $retired.sequence -ge $new.sequence -or
        $retired.tick -lt $holdTick -or $new.tick -lt $retired.tick -or
        $new.elapsedNs -lt $retired.elapsedNs) { throw 'Rejoin Host lifecycle differs' }

    $lifecycle = $Origins.Lifecycle
    if ($Origins.Status -cne 'proved' -or $Origins.ProofId -cne $ProofId -or $Origins.RunId -cne $Identity.RunId -or
        !$Origins.Presentation -or !$Origins.SourceRefs.Count -or
        $lifecycle.OriginalProcess -ne $Identity.BOriginal -or
        $lifecycle.ReplacementProcess -ne $Identity.BReplacement) { throw 'Missing independent rejoin process origins' }
    foreach ($key in 'OriginalStartOrder','OriginalExitOrder','ReplacementStartOrder','ReplacementAttemptOrder') {
        if (!(Test-LiveNativePositiveInteger $lifecycle[$key])) { throw "Missing independent rejoin process $key" }
    }
    if ($lifecycle.OriginalStartOrder -ge [Math]::Min($lifecycle.OriginalExitOrder,$lifecycle.ReplacementStartOrder) -or
        $lifecycle.ReplacementStartOrder -gt $lifecycle.ReplacementAttemptOrder) { throw 'Invalid rejoin process order' }
    if ($ProofId -ceq 'crash-rejoin-inside-timeout') {
        if ($lifecycle.OriginalExitKind -cne 'Crash' -or $lifecycle.OriginalExitOrder -ge $lifecycle.ReplacementStartOrder) {
            throw 'Original crash did not precede replacement start'
        }
    } elseif ($lifecycle.ReplacementAttemptOrder -ge $lifecycle.OriginalExitOrder) {
        throw 'Original process did not overlap replacement presentation'
    }

    $held = Get-LiveRejoinMatchedState $commits $publications $original $old $holdTick
    if ($held.Publication.sequence -le $old.sequence -or $held.Publication.sequence -ge $retired.sequence) {
        throw 'Original holding publication was outside the observed attempt'
    }
    $baselineTick = $replacement.baseline.tick
    if (!(Test-LiveNativePositiveInteger $baselineTick) -or $baselineTick -lt $new.tick -or $baselineTick -gt $baselineDeadline) {
        throw 'Replacement first baseline misses its original deadline'
    }
    $baseline = Get-LiveRejoinMatchedState $commits $publications $replacement $new $baselineTick
    if (!$baseline.Client.baseline -or $baseline.Client.line -ne $replacement.baseline.line -or
        $baseline.Client.line -ne $Origins.BaselineLine -or
        $Origins.Presentation.BaselineLine -ne $baseline.Client.line -or $Origins.Presentation.BaselineTick -ne $baselineTick -or
        $Origins.Presentation.Epoch -ne $new.epoch -or $Origins.Presentation.Process -ne $replacement.Process -or
        $baseline.Publication.sequence -le $new.sequence -or
        ($Origins.Contains('BaselineSequence') -and $Origins.BaselineSequence -ne $baseline.Publication.sequence)) {
        throw 'Replacement baseline does not reference the original Host publication and recipient row'
    }

    $expected = $Registry.Variants[$ProofId].Expected
    $body = $held.State.bodyId
    if ($held.State.owner -ne $old.player -or $held.State.positionMm[0] -ne $expected.OriginalXmm -or
        $held.State.contacts -ne $expected.OriginalHits -or $baseline.State.bodyId -ne $body -or
        $null -ne $baseline.State.owner -or $baseline.State.positionMm[0] -ne $expected.BaselineXmm -or
        $baseline.State.contacts -ne $expected.BaselineHits) { throw 'Rejoin hold or baseline state differs' }

    $oldSendTick = $motionTick - $Registry.InputLeadTicks
    $retiredBeforeSend = $ProofId -ceq 'concurrent-same-player' -and $retired.tick -lt $oldSendTick
    $oldOffers = Get-LiveRejoinInputOffers $Registry $ProofId BOriginal $anchor $original $old -AllowRetiredOfferAbsent:$retiredBeforeSend
    $oldMotion = if ($ProofId -ceq 'concurrent-same-player') {
        $oldOffer = $oldOffers[[string]$motionTick]
        $oldCollections = @($collected.Values | Where-Object {
            $_.peer -eq $old.peer -and $_.epoch -eq $old.epoch -and $_.targetTick -eq $motionTick
        })
        if ((!$oldOffer -and $oldCollections.Count) -or @($oldCollections | Where-Object inputSequence -NE $oldOffer.sequence).Count) {
            throw 'Original concurrent collection does not match the observed old offer'
        }
        @{
            Status=if ($oldOffer) { 'observed-offer-no-applied-effect' } else { 'retired-before-send-no-offer-observed' }
            OfferLine=$oldOffer.line; CollectionRefs=@($oldCollections.sequence | Sort-Object)
            RetirementRef=$retired.sequence
        }
    }
    $newOffers = Get-LiveRejoinInputOffers $Registry $ProofId BReplacement $anchor $replacement $new
    $oldTakeTick = Get-LiveScenarioTick $anchor 30
    $oldTake = Get-LiveRejoinAppliedEffect $effects.ToArray() $collected $commits[[string]$oldTakeTick] $old $oldOffers[[string]$oldTakeTick] take
    if ($oldTake.Commit.snapshot.owner -ne $old.player -or $oldTake.Commit.snapshot.bodyId -ne $body) {
        throw 'Original take does not resolve to the holding body'
    }
    $take = Get-LiveRejoinAppliedEffect $effects.ToArray() $collected $commits[[string]$takeTick] $new $newOffers[[string]$takeTick] take
    $motion = Get-LiveRejoinAppliedEffect $effects.ToArray() $collected $commits[[string]$motionTick] $new $newOffers[[string]$motionTick] right
    if (@($effects | Where-Object { $_.tick -ge $baselineTick -and $_.tick -le $finalTick }).Count -ne 2) {
        throw 'Unexpected second or unattributed applied rejoin action'
    }

    $cue = Get-LiveRejoinUniqueRow @($rows | Where-Object { $_.kind -ceq 'committedCue' -and $_.tick -ge $old.tick -and $_.tick -le $finalTick }) 'original committed cue'
    $cuePub = Get-LiveRejoinUniqueRow @($rows | Where-Object { $_.kind -ceq 'publishCue' -and $_.peer -eq $old.peer -and $_.epoch -eq $old.epoch -and $_.id -eq $cue.id -and $_.tick -eq $cue.tick }) 'original cue publication'
    $cueSeen = Get-LiveRejoinUniqueRow @($original.cues | Where-Object { $_.deliveredThrough -le $holdTick }) 'original recipient cue'
    $receiptTick = $original.snapshots[[string]$cueSeen.deliveredThrough]
    $origin = Get-LiveRejoinContactOrigin $rows $commits $cue $body $old.tick $Identity.HostProcess
    if ($original.cues -isnot [array] -or $replacement.cues -isnot [array] -or
        !(Test-LiveNativePositiveInteger $cue.id) -or $cue.tick -gt $holdTick -or $cueSeen.id -ne $cue.id -or
        $cueSeen.tick -ne $cue.tick -or $cuePub.sequence -le $cue.sequence -or $cuePub.sequence -gt $held.Publication.sequence -or
        !(Test-LiveNativePositiveInteger $cueSeen.line) -or !$receiptTick -or $receiptTick.epoch -ne $old.epoch -or
        $cueSeen.deliveredThrough -lt $cue.tick -or $receiptTick.line -ge $cueSeen.line -or
        @($original.cues | Where-Object id -EQ $cue.id).Count -ne 1 -or
        @($replacement.cues | Where-Object { $_.deliveredThrough -le $finalTick -or $_.id -eq $cue.id }).Count -or
        @($rows | Where-Object { $_.kind -ceq 'publishCue' -and $_.peer -eq $new.peer -and $_.epoch -eq $new.epoch -and ($_.tick -le $finalTick -or $_.id -eq $cue.id) }).Count) {
        throw 'Missing original cue proof or replayed replacement cue'
    }

    $links = [Collections.Generic.List[object]]::new()
    $previous = $null
    $ticks = @($baselineTick..$finalTick)
    foreach ($tick in $ticks) {
        $matched = Get-LiveRejoinMatchedState $commits $publications $replacement $new $tick
        $state = $matched.State
        $wantedOwner = if ($tick -ge $takeTick) { $new.player }
        $wantedX = if ($tick -ge $motionTick) { $expected.MoveXmm } else { $expected.BaselineXmm }
        $delta = if ($tick -eq $motionTick) { 10 } else { 0 }
        if ($tick -eq $takeTick -and (!$previous -or $previous.State.revision -ne $take.Effect.beforeRevision)) {
            throw 'Replacement take prior revision differs from confirmed prior state'
        }
        if ($state.owner -ne $wantedOwner -or $state.bodyId -ne $body -or $state.positionMm[0] -ne $wantedX -or
            ($state.positionMm[1..2] -join '|') -cne ($baseline.State.positionMm[1..2] -join '|') -or
            $state.contacts -ne $baseline.State.contacts -or
            !(Test-LiveRejoinInteger $matched.Commit.afterXMm) -or !(Test-LiveRejoinInteger $matched.Commit.beforeXMm) -or
            $matched.Commit.afterXMm -ne $wantedX -or $matched.Commit.beforeXMm -ne ($wantedX-$delta) -or
            $matched.Client.baseline -ne ($tick -eq $baselineTick) -or
            ($previous -and ($matched.Client.line -le $previous.Client.line -or
                $matched.Commit.sequence -le $previous.Commit.sequence -or $state.revision -lt $previous.State.revision))) {
            throw "Rejoin state or single-effect sequence differs at tick $tick"
        }
        $links.Add(@{ Tick=$tick; Commit=$matched.Commit.sequence; Publication=$matched.Publication.sequence; RecipientLine=$matched.Client.line })
        $previous = $matched
    }
    if ($previous.State.revision -le $baseline.State.revision) { throw 'Missing revised replacement state' }

    @{
        ProofId=$ProofId; RunId=$Identity.RunId; SessionId=$Identity.SessionId; HostProcess=$Identity.HostProcess
        AuthorityJournalSha256=$Identity.AuthorityJournalSha256; AnchorTick=$anchor; DroppedRecords=$footer.droppedRecords
        Lifecycle=$lifecycle
        Host=@{
            Original=@{ Process=$original.Process; Peer=$old.peer; Epoch=$old.epoch; Generation=$old.epoch; Player=$old.player
                HostProcess=$Identity.HostProcess; Body=$body; OwnerGeneration=$old.epoch; Tick=$holdTick
                Xmm=$held.State.positionMm[0]; Hits=$held.State.contacts; AdmissionSequence=$old.sequence }
            Replacement=@{ Process=$replacement.Process; Peer=$new.peer; Epoch=$new.epoch; Generation=$new.epoch; Player=$new.player
                HostProcess=$Identity.HostProcess; Sequence=$new.sequence; ElapsedNs=$new.elapsedNs }
            Retirement=@{ HostProcess=$Identity.HostProcess; Generation=$old.epoch; Reason='replaced'
                Sequence=$retired.sequence; ElapsedNs=$retired.elapsedNs }
            Baseline=@{ HostProcess=$Identity.HostProcess; Generation=$new.epoch; Process=$replacement.Process; Body=$body
                Tick=$baselineTick; RecipientTick=$baseline.Client.tick; Xmm=$baseline.State.positionMm[0]
                RecipientXmm=$baseline.Client.positionMm[0]; Hits=$baseline.State.contacts; RecipientHits=$baseline.Client.contacts
                Revision=$baseline.State.revision; RecipientRevision=$baseline.Client.revision; OwnerGeneration=$null
                RecipientOwnerGeneration=$null; RecipientFirstBaseline=$baseline.Client.baseline; Sequence=$baseline.Publication.sequence
                CueIds=@() }
        }
        Motion=@{
            HostProcess=$Identity.HostProcess; Body=$body; RecipientProcess=$replacement.Process; RecipientTick=$previous.Client.tick
            RecipientGeneration=$new.epoch; ObservedTicks=$ticks; CueIds=@(); FinalXmm=$previous.State.positionMm[0]
            RecipientXmm=$previous.Client.positionMm[0]; FinalHits=$previous.State.contacts; RecipientHits=$previous.Client.contacts
            PeakControllingGenerations=1; FinalOwnerGeneration=$new.epoch; RecipientOwnerGeneration=$new.epoch
            FinalRevision=$previous.State.revision; RecipientRevision=$previous.Client.revision
            MotionEffects=@(@{Generation=$motion.Effect.epoch; Tick=$motion.Commit.tick
                DeltaXmm=($motion.Commit.afterXMm-$motion.Commit.beforeXMm); RequestId=$motion.Commit.requestId})
        }
        SourceRefs=@{
            Lifecycle=$Origins.SourceRefs
            Hold=@{ Commit=$held.Commit.sequence; Publication=$held.Publication.sequence; RecipientLine=$held.Client.line }
            Cue=@{ Commit=$cue.sequence; ContactCommit=$origin.ContactCommit; Acknowledgement=$origin.Acknowledgement
                Publication=$cuePub.sequence; RecipientLine=$cueSeen.line }
            OriginalTake=@{ InputLine=$oldTake.Offer.line; Collection=$oldTake.Collection.sequence; CollectOrdinal=$oldTake.Collection.collectOrdinal; Effect=$oldTake.Effect.sequence; Commit=$oldTake.Commit.sequence }
            ReplacementTake=@{ InputLine=$take.Offer.line; Collection=$take.Collection.sequence; CollectOrdinal=$take.Collection.collectOrdinal; Effect=$take.Effect.sequence; Commit=$take.Commit.sequence }
            ReplacementMotion=@{ InputLine=$motion.Offer.line; Collection=$motion.Collection.sequence; CollectOrdinal=$motion.Collection.collectOrdinal; Effect=$motion.Effect.sequence; Commit=$motion.Commit.sequence }
            OldConcurrentMotion=$oldMotion; Ticks=$links.ToArray()
        }
    }
}
