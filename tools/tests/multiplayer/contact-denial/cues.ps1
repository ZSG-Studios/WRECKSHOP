#Requires -Version 7.2
# Pure projection. Caller independently binds closed, lossless originals and QA57
# baselines to PH39 Binding + Roles. No grant, guest or eligibility decision here.
function Read-ContactCueProjection($Binding,$Journal,$Authority,$Clients,$OriginalLines) {
    function NumberOf($v) {
        if (($v -isnot [long] -and $v -isnot [int]) -or $v -lt 1) { throw 'Invalid cue integer' }
        [long]$v
    }
    function SingleRow($rows,$label) {
        if (@($rows).Count -ne 1) { throw "Expected one $label" }
        $rows[0]
    }
    $t=NumberOf $Binding.AnchorTick
    $body=NumberOf $Binding.BodyId
    if ($t -gt [long]::MaxValue-110 -or $Binding.Role -cne 'A:1' -or
        (NumberOf $Binding.Player) -ne (NumberOf $Binding.Roles.A.Player)) { throw 'Wrong episode' }
    $tick=$t+103
    $h=$Journal.Header
    if ($h.kind -cne 'authorityCapture' -or (NumberOf $h.schemaVersion) -ne 1 -or
        (NumberOf $h.runId) -ne (NumberOf $Binding.Run) -or (NumberOf $h.sessionId) -ne (NumberOf $Binding.Session) -or
        (NumberOf $h.process) -ne (NumberOf $Binding.HostProcess)) { throw 'Foreign Host' }
    $rows=$Journal.Rows
    for ($i=0;$i -lt $rows.Count;$i++) {
        if ((NumberOf $rows[$i].sequence) -ne $i+1) { throw 'Host order' }
    }
    if ($Authority.Count -ne 52) { throw 'Missing physical projection' }
    foreach ($offset in 63,102) {
        $edge=$Authority[$offset-59]
        $native=SingleRow @($rows|Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $t+$offset }) 'begin'
        if ($edge.Tick -isnot [long] -or $edge.Tick -ne $t+$offset -or (NumberOf $native.tick) -ne $edge.Tick -or
            $edge.BodyId -isnot [string] -or $edge.BodyId -cne [string]$body -or $edge.Edge -cne 'begin' -or
            $edge.EdgeRef -isnot [string] -or $edge.EdgeRef -cne "authority:$($native.sequence)" -or
            $native.began -isnot [bool] -or !$native.began -or (NumberOf $native.snapshot.bodyId) -ne $body) {
            throw 'Wrong physical attribution'
        }
    }
    $finalLane=SingleRow @($rows|Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $tick }) 'restored cue lane'
    # Dedicated encounter only. Check the whole original cue stream, including replay.
    $cue=SingleRow @($rows|Where-Object kind -CEQ committedCue) 'Host cue'
    $id=NumberOf $cue.id
    $ack=SingleRow @($rows|Where-Object { $_.kind -ceq 'validatedWorkerReply' -and $null -ne $_.contact }) 'Host contact'
    if ((NumberOf $cue.tick) -ne $tick -or (NumberOf $ack.tick) -ne $tick -or
        (NumberOf $ack.contact.bodyId) -ne $body -or (NumberOf $ack.contact.beginTick) -ne $tick-1 -or
        (NumberOf $ack.contact.cueId) -ne $id -or $ack.contactAck -isnot [bool] -or !$ack.contactAck -or
        $native.sequence -ge $ack.sequence -or $ack.sequence -ge $cue.sequence) { throw 'Wrong restored event' }
    $pub=@($rows|Where-Object kind -CEQ publishCue)
    if ($pub.Count -ne 2) { throw 'Expected two publications' }
    foreach ($k in 'Process','Peer','Epoch','Player') {
        if ((NumberOf $Binding.Roles.A[$k]) -eq (NumberOf $Binding.Roles.B[$k])) { throw 'Aliased originals' }
    }
    function ProjectCue($role,$source) {
        @{Role=$role;Id=[string]$id;BodyId=[string]$body;BeginRef=$edge.EdgeRef;CommittedTick=$tick;SourceRef=$source}
    }
    $out=@(ProjectCue 'Host' "authority:$($cue.sequence)")
    $links=@{}
    foreach ($role in 'A','B') {
        $who=$Binding.Roles[$role]
        $client=$Clients[$role]
        $head=$client.Header
        if ($who.Role -cne $role -or (NumberOf $who.Attempt) -ne 1 -or $who.Process -eq $h.process -or
            $head.kind -cne 'capture' -or $head.role -cne 'client' -or (NumberOf $head.schemaVersion) -ne 1 -or
            (NumberOf $head.runId) -ne $Binding.Run -or (NumberOf $head.sessionId) -ne $Binding.Session -or
            (NumberOf $head.process) -ne $who.Process) { throw 'Wrong original recipient' }
        $p=SingleRow @($pub|Where-Object { $_.peer -eq $who.Peer -and $_.epoch -eq $who.Epoch }) 'recipient publication'
        if ((NumberOf $p.peer) -ne $who.Peer -or (NumberOf $p.epoch) -ne $who.Epoch -or
            (NumberOf $p.id) -ne $id -or (NumberOf $p.tick) -ne $tick -or $p.sequence -le $cue.sequence) { throw 'Wrong publication' }
        if ($p.sequence -ge $finalLane.sequence) { throw 'Restored cue publication does not precede the +103 lane commit' }
        $original=$OriginalLines[$role]
        if ($original -isnot [Collections.IDictionary] -or $original.SourceRef -isnot [string] -or !$original.SourceRef -or
            $original.Process -isnot [long] -or $original.Process -ne $who.Process -or
            $original.Epoch -isnot [long] -or $original.Epoch -ne $who.Epoch -or
            $original.BaselineLine -isnot [long] -or $original.BaselineLine -lt 1 -or
            $original.CueLine -isnot [long] -or $original.CueLine -le $original.BaselineLine) {
            throw "Missing independent original lines for $role"
        }
        $line=0;$through=0;$delivery=$null
        foreach ($row in $client.Rows) {
            if ((NumberOf $row.line) -le $line -or (NumberOf $row.epoch) -ne $who.Epoch) { throw 'Recipient order or epoch' }
            $line=$row.line
            $at=NumberOf $row.tick
            if ($row.kind -ceq 'client_observation') {
                if ($row.bodyId -isnot [string] -or $row.bodyId -cne [string]$body -or
                    $row.baseline -isnot [bool] -or $row.baseline -ne ($through -eq 0) -or $at -le $through -or
                    ($row.baseline -and ($at -ne (NumberOf $who.BaselineTick) -or $at -gt $t+24))) { throw 'Wrong confirmation' }
                if ($row.baseline -and $line -ne $original.BaselineLine) { throw "Original baseline line differs for $role" }
                $through=$at
            } elseif ($row.kind -ceq 'client_cue') {
                if ($delivery) { throw 'Duplicate delivery' }
                if ($row.id -isnot [string] -or $row.id -cne [string]$id -or $at -ne $tick) { throw 'Wrong delivery' }
                if ($through -lt $tick -or $through -gt $t+110) { throw 'Outside confirmation window' }
                if ($line -ne $original.CueLine) { throw "Original cue line differs for $role" }
                $delivery=@{Line=$line;DeliveredThrough=$through;PublishSequence=$p.sequence}
            } else { throw 'Unexpected recipient row' }
        }
        if (!$delivery -or $through -lt $t+110) { throw 'Incomplete delivery' }
        $links[$role]=$delivery
        $out+=ProjectCue "${role}:1" "${role}:1:$($who.Process):$($delivery.Line)"
    }
    @{Cues=$out;ContactSequence=$ack.sequence;Deliveries=$links;GuestVerdict='Missing-Daybreak'}
}
