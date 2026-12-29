#Requires -Version 7.2
# Pass original terminal observations under the caller's independently checked byte, role and plan pins.
function Get-LiveViewerDisplayInteger($Value, [string]$Label, [long]$Minimum=1) {
    if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt $Minimum) {
        throw "Invalid viewer display integer: $Label"
    }
    [long]$Value
}

function Get-LiveViewerDisplayOne([object[]]$Matches, [string]$Label) {
    if ($Matches.Count -ne 1) { throw "Missing or duplicate viewer display $Label" }
    $Matches[0]
}

# The Host writes the applied marker and outbound state during FixedUpdate.
# The same tick's laneCommit is captured later, in FixedPostUpdate.
function Assert-LiveViewerDisplayPublishOrder($Observation, $Commit) {
    if ((Get-LiveViewerDisplayInteger $Observation.tick 'published tick') -ne
            (Get-LiveViewerDisplayInteger $Commit.tick 'published commit tick') -or
        (Get-LiveViewerDisplayInteger $Observation.sequence 'published sequence') -ge
            (Get-LiveViewerDisplayInteger $Commit.sequence 'published commit sequence')) {
        throw 'Viewer display observation must precede its same-tick commit'
    }
}

function Assert-LiveViewerDisplaySnapshot($State, $Canonical, [int]$X, [int]$Contacts, [bool]$Client) {
    if ($State.positionMm -isnot [array] -or $State.positionMm.Count -ne 3) {
        throw 'Missing viewer display position'
    }
    foreach ($coordinate in $State.positionMm) {
        $null = Get-LiveViewerDisplayInteger $coordinate coordinate ([long]::MinValue)
    }
    foreach ($name in 'bodyId','owner') {
        if ($Client) {
            # Read-ObservationClient deliberately retains these IDs as decimal text.
            if ($State[$name] -isnot [string] -or $State[$name] -cnotmatch '\A[1-9][0-9]*\z') {
                throw "Invalid original client display $name"
            }
        } else {
            $null = Get-LiveViewerDisplayInteger $State[$name] $name
        }
        if ([string]$State[$name] -cne [string]$Canonical[$name]) { throw "Viewer display changed $name" }
    }
    $revision = Get-LiveViewerDisplayInteger $State.revision revision 0
    $hits = Get-LiveViewerDisplayInteger $State.contacts contacts 0
    if ($revision -ne $Canonical.revision -or $hits -ne $Contacts -or
        ($State.positionMm -join '|') -cne "$X|0|0") { throw 'Viewer display payload differs' }
}

function Confirm-LiveViewerDisplay {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary]$Binding,
        [Parameter(Mandatory)][Collections.IDictionary]$Journal,
        [Parameter(Mandatory)][object[]]$Accepted,
        [Parameter(Mandatory)][Collections.IDictionary]$Recipients,
        [Parameter(Mandatory)][Collections.IDictionary]$WorkerJoin
    )

    foreach ($field in 'RunId','SessionId','HostProcess','WorkerProcess','AnchorTick','BodyId') {
        $null = Get-LiveViewerDisplayInteger $Binding[$field] $field
    }
    $anchor=$Binding.AnchorTick
    if ($anchor -gt [long]::MaxValue-1469) { throw 'Viewer display anchor outside tick range' }
    $roles=$Binding.Roles
    foreach ($role in 'A','B') {
        foreach ($key in 'Player','Peer','Epoch','Process') {
            $null = Get-LiveViewerDisplayInteger $roles[$role][$key] "$role $key"
        }
        $stream=$Recipients[$role]
        if ($stream.RunId -ne $Binding.RunId -or $stream.SessionId -ne $Binding.SessionId -or
            $stream.Process -ne $roles[$role].Process -or $stream.Complete -isnot [bool] -or !$stream.Complete -or
            (Get-LiveViewerDisplayInteger $stream.Dropped "$role losses" 0) -ne 0 -or
            $stream.Observations.baseline.epoch -ne $roles[$role].Epoch -or $null -eq $stream.Observations.cues) {
            throw "Viewer display $role stream is incomplete or mismatched"
        }
    }
    if ($roles.A.Player -eq $roles.B.Player -or $roles.A.Peer -eq $roles.B.Peer -or $roles.A.Epoch -eq $roles.B.Epoch -or
        @($Binding.HostProcess,$Binding.WorkerProcess,$roles.A.Process,$roles.B.Process | Sort-Object -Unique).Count -ne 4) {
        throw 'Viewer display roles alias'
    }

    $header=$Journal.Header
    $footer=$Journal.Footer
    $rows=$Journal.Rows
    if ($header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or $header.runId -ne $Binding.RunId -or
        $header.sessionId -ne $Binding.SessionId -or $header.process -ne $Binding.HostProcess -or
        $rows -isnot [array] -or !$rows.Count -or $footer.kind -cne 'end' -or
        $footer.complete -isnot [bool] -or !$footer.complete -or $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.written -ne $rows.Count -or $footer.attempted -ne $rows.Count -or $footer.lastTick -lt $anchor+1469 -or
        $rows[-1].kind -cne 'hostStop' -or $rows[-1].tick -ne $footer.lastTick -or $rows[-1].appExitCode -ne 0) {
        throw 'Missing complete original viewer display journal'
    }
    foreach ($key in 'droppedRecords','incompleteTicks','workerTelemetryDrops') {
        if ((Get-LiveViewerDisplayInteger $footer[$key] $key 0) -ne 0) { throw "Viewer display journal has $key" }
    }
    for ($i=0;$i -lt $rows.Count;$i++) {
        if ((Get-LiveViewerDisplayInteger $rows[$i].sequence sequence) -ne $i+1) { throw 'Viewer display journal source order differs' }
    }
    foreach ($role in 'A','B') {
        $bound=$roles[$role]
        $timed=@(foreach ($row in $rows) {
            if ($row.kind -cne 'admittedPeer' -or $row.peer -ne $bound.Peer -or
                $row.epoch -ne $bound.Epoch -or $row.player -ne $bound.Player -or $null -eq $row.tick) { continue }
            Get-LiveViewerDisplayInteger $row.tick "$role admission tick"
        })
        $admissionTick=Get-LiveViewerDisplayOne $timed "$role timed admission"
        if ($admissionTick -ge $anchor+1214) { throw "Viewer display $role admission was not before the cutoff" }
    }

    $expected=@(
        @{Signal='position-hidden'; Step='hidePosition'; Deadline=1280; Sample=1294; X=-80; Hits=2; BX=0; BHits=2}
        @{Signal='contact-hidden'; Step='hideContact'; Deadline=1360; Sample=1376; X=-60; Hits=3; BX=-60; BHits=0}
        @{Signal='grants-restored'; Step='restore'; Deadline=1440; Sample=1469; X=100; Hits=3; BX=100; BHits=3}
    )
    $display=@($rows | Where-Object kind -CEQ viewerDisplay)
    if ($display.Count -ne 3 -or $Accepted.Count -ne 3) { throw 'Viewer display needs three accepted and three emitted transitions' }
    $previousTick=$anchor
    $previousRef=0
    $samples=@(for($i=0;$i -lt $expected.Count;$i++){
        $check=$expected[$i]
        $entry=$Accepted[$i]
        $row=$display[$i]
        foreach($field in 'RunId','SessionId','HostProcess','Player','AnchorTick'){
            $null=Get-LiveViewerDisplayInteger $entry[$field] "accepted $field"
        }
        $target=Get-LiveViewerDisplayInteger $entry.Tick 'accepted tick'
        $ref=Get-LiveViewerDisplayInteger $entry.SourceOrdinal 'accepted source ordinal'
        if ($entry.Accepted -isnot [bool] -or !$entry.Accepted -or $entry.Signal -cne $check.Signal -or
            $entry.RunId -ne $Binding.RunId -or $entry.SessionId -ne $Binding.SessionId -or
            $entry.HostProcess -ne $Binding.HostProcess -or $entry.Player -ne $roles.B.Player -or
            $entry.AnchorTick -ne $anchor -or $ref -le $previousRef -or $target -le $previousTick -or
            $target -ge $anchor+$check.Deadline) { throw "Invalid, stale or late accepted display transition: $($check.Signal)" }
        foreach($field in 'player','anchorTick','targetTick','tick'){
            $null=Get-LiveViewerDisplayInteger $row[$field] $field
        }
        if ($row.player -ne $roles.B.Player -or $row.anchorTick -ne $anchor -or $row.step -cne $check.Step -or
            $row.targetTick -ne $target) { throw "Viewer display marker does not bind the accepted $($check.Signal)" }
        if ($row.outcome -ceq 'missed') { throw "Viewer display transition missed: $($check.Signal)" }
        if ($row.outcome -cne 'applied' -or $row.tick -ne $target) { throw "Viewer display transition was not applied at the accepted tick: $($check.Signal)" }
        if (@($rows | Where-Object {
            $_.kind -cin 'publishState','publishCue' -and $_.tick -eq $target -and
            $_.peer -in $roles.A.Peer,$roles.B.Peer -and $_.sequence -lt $row.sequence
        }).Count) { throw "Viewer display outbound observation precedes the applied marker: $($check.Signal)" }
        $tick=$anchor+$check.Sample
        $commit=Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $tick }) "$($check.Signal) Host sample"
        if ($commit.snapshotStatus -cne 'observed' -or $commit.snapshot.bodyId -ne $Binding.BodyId -or
            $commit.snapshot.owner -ne $roles.B.Player) { throw 'Missing original canonical viewer display state' }
        Assert-LiveViewerDisplaySnapshot $commit.snapshot $commit.snapshot $check.X $check.Hits $false
        $refs=@{}
        foreach($role in 'A','B'){
            $bound=$roles[$role]
            $pub=Get-LiveViewerDisplayOne @($rows | Where-Object {
                $_.kind -ceq 'publishState' -and $_.peer -eq $bound.Peer -and $_.epoch -eq $bound.Epoch -and $_.tick -eq $tick
            }) "$role $($check.Signal) publication"
            Assert-LiveViewerDisplayPublishOrder $pub $commit
            $view=$Recipients[$role].Observations.snapshots[[string]$tick]
            if ($pub.sequence -le $row.sequence -or !$view -or $view.tick -ne $tick -or $view.epoch -ne $bound.Epoch -or
                (Get-LiveViewerDisplayInteger $view.line "$role original observation line") -le 0) {
                throw "Viewer display $role publication or confirmed chronology differs"
            }
            $x=if($role -ceq 'B'){$check.BX}else{$check.X}
            $hits=if($role -ceq 'B'){$check.BHits}else{$check.Hits}
            Assert-LiveViewerDisplaySnapshot $pub.state $commit.snapshot $x $hits $false
            Assert-LiveViewerDisplaySnapshot $view $commit.snapshot $x $hits $true
            $refs[$role]=@{ Publication=$pub.sequence; ClientLine=$view.line }
        }
        $previousTick=$tick
        $previousRef=$ref
        @{ Signal=$check.Signal; AcceptedSource=$ref; AppliedSequence=$row.sequence; Tick=$tick; Commit=$commit.sequence; Recipients=$refs }
    })

    foreach ($physical in @(
        @{Offset=1280; Before=-90; After=-80}
        @{Offset=1360; Before=-80; After=-70}
    )) {
        $tick=$anchor+$physical.Offset
        $edge=Get-LiveViewerDisplayOne @($rows | Where-Object {
            $_.kind -ceq 'laneCommit' -and $_.tick -eq $tick
        }) "physical pre-entry step $($physical.Offset)"
        if ($edge.snapshotStatus -cne 'observed' -or $edge.snapshot.bodyId -ne $Binding.BodyId -or
            $edge.snapshot.contacts -ne 2 -or $edge.beforeXMm -ne $physical.Before -or $edge.afterXMm -ne $physical.After -or
            $edge.began -isnot [bool] -or $edge.began -or $edge.ended -isnot [bool] -or $edge.ended -or
            $edge.overlapping -isnot [bool] -or $edge.overlapping) { throw 'Viewer display physical pre-entry step differs' }
    }
    $beginTick=$anchor+1361
    $exitTick=$anchor+1454
    $begin=Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $beginTick }) 'physical begin'
    $exit=Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $exitTick }) 'physical exit'
    if ($begin.began -isnot [bool] -or !$begin.began -or $begin.overlapping -isnot [bool] -or !$begin.overlapping -or
        $begin.beforeXMm -ne -70 -or $begin.afterXMm -ne -60 -or $begin.snapshot.contacts -ne 3 -or
        $exit.ended -isnot [bool] -or !$exit.ended -or $exit.overlapping -isnot [bool] -or $exit.overlapping -or
        $exit.beforeXMm -ne 80 -or $exit.afterXMm -ne 90 -or $exit.snapshot.contacts -ne 3 -or
        $begin.snapshot.bodyId -ne $Binding.BodyId -or $exit.snapshot.bodyId -ne $Binding.BodyId) { throw 'Viewer display physical begin or exit differs' }
    $extraEdges=@($rows | Where-Object {
        $_.kind -ceq 'laneCommit' -and $_.tick -ge $anchor+1214 -and $_.tick -le $anchor+1469 -and
        (($_.began -ceq $true -and $_.tick -ne $beginTick) -or ($_.ended -ceq $true -and $_.tick -ne $exitTick))
    })
    if ($extraEdges.Count) { throw 'Extra physical edge in the viewer display window' }
    $cue=Get-LiveViewerDisplayOne @($rows | Where-Object {
        $_.kind -ceq 'committedCue' -and $_.tick -ge $anchor+1214 -and $_.tick -le $anchor+1469
    }) 'actual committed cue'
    $cueId=Get-LiveViewerDisplayInteger $cue.id 'committed cue ID'
    $ack=Get-LiveViewerDisplayOne @($rows | Where-Object {
        $_.kind -ceq 'validatedWorkerReply' -and $_.tick -eq $cue.tick -and $_.contact.cueId -eq $cueId
    }) 'validated cue acknowledgment'
    $linked=Get-LiveViewerDisplayOne @($WorkerJoin.completions | Where-Object {
        $_.exchange.requestId -eq $ack.requestId -and $_.exchange.incarnation -eq $ack.incarnation -and
        $_.exchange.tick -eq $cue.tick
    }) 'independent worker decoded reply'
    $exchange=Get-LiveViewerDisplayOne @($rows | Where-Object {
        $_.kind -ceq 'worker' -and $_.requestId -eq $ack.requestId -and $_.incarnation -eq $ack.incarnation -and $_.tick -eq $cue.tick
    }) 'original host exchange'
    if ($exchange.sequence -ne $linked.exchange.sequence -or $exchange.sequence -ge $ack.sequence -or
        $exchange.outcome -cne 'reply' -or
        $cue.tick -le $beginTick -or $cue.tick -gt $anchor+1376 -or $begin.sequence -ge $ack.sequence -or
        $ack.sequence -ge $cue.sequence -or $ack.contactAck -isnot [bool] -or !$ack.contactAck -or
        $ack.contact.bodyId -ne $Binding.BodyId -or $ack.contact.beginTick -ne $beginTick -or
        $linked.hostProcess -ne $Binding.HostProcess -or $linked.workerProcess -ne $Binding.WorkerProcess -or
        $linked.disposition -cne 'validated' -or $linked.completion.outcome -cne 'reply' -or
        $linked.validatedWorkerReply.sourceSequence -ne $ack.sequence -or
        (Get-LiveViewerDisplayInteger $linked.workerReplyValues.contactAck 'physical worker acknowledgment' 0) -ne 1) {
        throw 'Viewer display cue lacks genuine validated physical lineage'
    }
    $publish=@($rows | Where-Object {
        $_.kind -ceq 'publishCue' -and ($_.id -eq $cueId -or ($_.tick -ge $anchor+1214 -and $_.tick -le $anchor+1469))
    })
    $aDelivery=@($Recipients.A.Observations.cues | Where-Object {
        $_.id -eq $cueId -or ($_.deliveredThrough -ge $anchor+1214 -and $_.deliveredThrough -le $anchor+1469)
    })
    $bDelivery=@($Recipients.B.Observations.cues | Where-Object {
        $_.id -eq $cueId -or ($_.deliveredThrough -ge $anchor+1214 -and $_.deliveredThrough -le $anchor+1469)
    })
    if ($publish.Count -ne 1 -or $publish[0].peer -ne $roles.A.Peer -or $publish[0].epoch -ne $roles.A.Epoch -or
        $publish[0].tick -ne $cue.tick -or $publish[0].id -ne $cueId -or $publish[0].sequence -le $cue.sequence -or
        $aDelivery.Count -ne 1 -or $aDelivery[0].id -ne $cueId -or $aDelivery[0].tick -ne $cue.tick -or
        $aDelivery[0].deliveredThrough -lt $cue.tick -or $aDelivery[0].deliveredThrough -gt $anchor+1376 -or $bDelivery.Count) {
        throw 'Viewer display cue publication, suppression or no-replay check failed'
    }
    @{
        Scope='full-viewer-display-only'; Samples=$samples
        Physical=@{ Begin=$begin.sequence; Exit=$exit.sequence; Ack=$ack.sequence; Cue=$cue.sequence; APublication=$publish[0].sequence }
    }
}
