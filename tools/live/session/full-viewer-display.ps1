#Requires -Version 7.2
# Caller supplies already parsed, independently verified public capture and plan inputs.

function Assert-LiveD29Journal($Run, $Journal) {
    foreach ($field in 'RunId','SessionId','HostProcess','AnchorTick') {
        $null = Get-LiveViewerDisplayInteger $Run[$field] $field
    }
    $header = $Journal.Header
    if ($Run.Mode -cne 'Full' -or $header.kind -cne 'authorityCapture' -or
        (Get-LiveViewerDisplayInteger $header.schemaVersion 'authority schema') -ne 1) {
        throw 'D29 requires the native ordinary Full authority capture'
    }
    foreach ($key in @(@('runId','RunId'),@('sessionId','SessionId'),@('process','HostProcess'))) {
        if ((Get-LiveViewerDisplayInteger $header[$key[0]] $key[0]) -ne $Run[$key[1]]) {
            throw 'D29 authority capture identity differs'
        }
    }
    if ($Journal.Rows -isnot [array] -or !$Journal.Rows.Count) { throw 'D29 authority rows are missing' }
    for ($i = 0; $i -lt $Journal.Rows.Count; $i++) {
        $row = $Journal.Rows[$i]
        if ($row -isnot [Collections.IDictionary] -or $row.kind -isnot [string] -or !$row.kind -or
            $row.kind -cin 'authorityCapture','end' -or
            (Get-LiveViewerDisplayInteger $row.sequence 'authority source ordinal') -ne $i + 1) {
            throw 'D29 authority source order differs'
        }
    }
}

function Assert-LiveD29BaselineState($State, $Body, $Owner, [int] $X, [int] $Contacts, [bool] $Client) {
    if ($State -isnot [Collections.IDictionary] -or !$State.Contains('owner')) {
        throw 'D29 baseline state lacks an explicit owner field'
    }
    if ($Client) {
        $bodyMatches = $State.bodyId -is [string] -and $State.bodyId -ceq [string]$Body
        $ownerMatches = if ($null -eq $Owner) {
            $null -eq $State.owner -or ($State.owner -is [string] -and $State.owner -ceq '')
        } else { $State.owner -is [string] -and $State.owner -ceq [string]$Owner }
    } else {
        $bodyMatches = (Get-LiveViewerDisplayInteger $State.bodyId 'native baseline body') -eq $Body
        $ownerMatches = if ($null -eq $Owner) { $null -eq $State.owner } else {
            (Get-LiveViewerDisplayInteger $State.owner 'native baseline owner') -eq $Owner
        }
    }
    if (!$bodyMatches -or !$ownerMatches -or $State.positionMm -isnot [array] -or $State.positionMm.Count -ne 3 -or
        (Get-LiveViewerDisplayInteger $State.contacts 'baseline contacts' 0) -ne $Contacts -or
        ($State.positionMm -join '|') -cne "$X|0|0") {
        throw 'D29 baseline body, owner or state differs from the original Full expectation'
    }
    foreach ($coordinate in $State.positionMm) {
        $null = Get-LiveViewerDisplayInteger $coordinate 'baseline coordinate' ([long]::MinValue)
    }
    $null = Get-LiveViewerDisplayInteger $State.revision 'baseline revision' 0
}

function Get-LiveD29BoundRole($Run, $Rows, $Recipient, [string] $Role, $OriginalA) {
    $registered = $Run.Roles[$Role]
    $process = Get-LiveViewerDisplayInteger $registered.Process "$Role original process"
    if ($registered.Role -cne $Role -or (Get-LiveViewerDisplayInteger $registered.Attempt "$Role attempt") -ne 1 -or
        (Get-LiveViewerDisplayInteger $Recipient.Process "$Role stream process") -ne $process -or
        (Get-LiveViewerDisplayInteger $Recipient.RunId "$Role stream run") -ne $Run.RunId -or
        (Get-LiveViewerDisplayInteger $Recipient.SessionId "$Role stream session") -ne $Run.SessionId) {
        throw "D29 $Role original recipient stream differs"
    }
    $header = $Recipient.Header
    if ($header.kind -cne 'capture' -or $header.role -cne 'client' -or
        (Get-LiveViewerDisplayInteger $header.schemaVersion "$Role client header schema") -ne 1 -or
        (Get-LiveViewerDisplayInteger $header.runId "$Role client header run") -ne $Run.RunId -or
        (Get-LiveViewerDisplayInteger $header.sessionId "$Role client header session") -ne $Run.SessionId -or
        (Get-LiveViewerDisplayInteger $header.process "$Role client header process") -ne $process) {
        throw "D29 $Role native client capture identity differs"
    }
    $signal = if ($Role -ceq 'A') { 'a-baseline' } else { 'b-first-join' }
    $phase = Get-LiveViewerDisplayOne @($Run.Phases | Where-Object signal -CEQ $signal) "$Role D29 registered baseline phase"
    if ($phase.role -cne $Role -or (Get-LiveViewerDisplayInteger $phase.attempt "$Role phase attempt") -ne 1 -or
        (Get-LiveViewerDisplayInteger $phase.process "$Role phase process") -ne $process -or
        $registered.Log -isnot [string] -or !$registered.Log -or
        $phase.log -isnot [string] -or $Recipient.Log -isnot [string] -or
        $phase.log -cne $registered.Log -or $Recipient.Log -cne $registered.Log) {
        throw "D29 $Role registered baseline phase source differs"
    }

    $baseline = $Recipient.Observations.baseline
    $epoch = Get-LiveViewerDisplayInteger $baseline.epoch "$Role baseline epoch"
    $tick = Get-LiveViewerDisplayInteger $baseline.tick "$Role baseline tick"
    $line = Get-LiveViewerDisplayInteger $baseline.line "$Role baseline source line"
    if ($baseline.baseline -isnot [bool] -or !$baseline.baseline -or
        (Get-LiveViewerDisplayInteger $phase.line "$Role phase line") -ne $line -or
        (Get-LiveViewerDisplayInteger $phase.tick "$Role phase tick") -ne $tick -or
        (Get-LiveViewerDisplayInteger $phase.epoch "$Role phase epoch") -ne $epoch -or
        (Get-LiveViewerDisplayInteger $registered.BaselineEpoch "$Role original record epoch") -ne $epoch) {
        throw "D29 $Role original baseline observation differs from its registered phase"
    }
    $body = Get-LiveViewerDisplayInteger $Run.BodyId 'selected Full body'
    $owner = if ($Role -ceq 'B') {
        if (!$OriginalA) { throw 'D29 B baseline requires the original A observation' }
        $OriginalA.Player
    }
    $x = if ($Role -ceq 'A') { -100 } else { 100 }
    $contacts = if ($Role -ceq 'A') { 0 } else { 1 }

    $admissions = @(foreach ($row in $Rows) {
        if ($row.kind -cne 'admittedPeer' -or $row.epoch -ne $epoch -or $null -eq $row.tick) { continue }
        $null = Get-LiveViewerDisplayInteger $row.epoch "$Role admission epoch"
        $null = Get-LiveViewerDisplayInteger $row.tick "$Role admission tick"
        $row
    })
    $admission = Get-LiveViewerDisplayOne $admissions "$Role D29 timed admission"
    $peer = Get-LiveViewerDisplayInteger $admission.peer "$Role admitted peer"
    $player = Get-LiveViewerDisplayInteger $admission.player "$Role admitted player"
    $published = Get-LiveViewerDisplayOne @($Rows | Where-Object {
        $_.kind -ceq 'publishState' -and $_.tick -eq $tick -and $_.epoch -eq $epoch -and $_.peer -eq $peer
    }) "$Role D29 baseline publication"
    foreach ($field in 'tick','epoch','peer') {
        $null = Get-LiveViewerDisplayInteger $published[$field] "$Role publication $field"
    }
    if ($Role -ceq 'B' -and ($process -eq $OriginalA.Process -or $epoch -eq $OriginalA.Epoch -or
        $peer -eq $OriginalA.Peer -or $player -eq $OriginalA.Player)) {
        throw 'D29 original A and B identities alias'
    }
    $cutoff = if ($Role -ceq 'A') { 20 } else { 784 }
    if ($admission.tick -gt $tick -or $tick -gt $Run.AnchorTick + $cutoff -or
        ($Role -ceq 'B' -and $admission.tick -lt $Run.AnchorTick + 184) -or
        $admission.sequence -ge $published.sequence) {
        throw "D29 $Role baseline publication or admission chronology differs"
    }
    Assert-LiveD29BaselineState $baseline $body $owner $x $contacts $true
    Assert-LiveD29BaselineState $published.state $body $owner $x $contacts $false
    if ($published.state.revision -ne $baseline.revision) { throw "D29 $Role baseline revisions disagree" }

    @{
        Role=$Role; Process=$process; Peer=$peer; Player=$player; Epoch=$epoch
        AdmissionTick=$admission.tick; AdmissionSequence=$admission.sequence
        BaselineTick=$tick; BaselineLine=$line; BaselinePublication=$published.sequence
    }
}

function Read-LiveD29OriginalPlayer {
    param($Run, $Journal, $Recipient, [ValidateSet('A','B')] [string] $Role, $OriginalARecipient)

    Assert-LiveD29Journal $Run $Journal
    $originalA = if ($Role -ceq 'B') {
        Get-LiveD29BoundRole $Run $Journal.Rows $OriginalARecipient 'A'
    }
    Get-LiveD29BoundRole $Run $Journal.Rows $Recipient $Role $originalA
}

function Confirm-LiveD29PublicCapture {
    param($Run, $Journal, $Recipients, $WorkerJoin, $Schedule)

    Assert-LiveD29Journal $Run $Journal
    $anchor = $Run.AnchorTick
    $body = Get-LiveViewerDisplayInteger $Run.BodyId 'observed body'
    $sourceTick = Get-LiveViewerDisplayInteger $Run.AnchorSourceTick 'observed anchor source'
    $lead = Get-LiveViewerDisplayInteger $Run.AnchorLeadTicks 'ordinary anchor lead' 2700
    if ($anchor -gt [long]::MaxValue - 1469 -or $anchor - $sourceTick -ne $lead) { throw 'D29 accepted base differs' }
    $rows = $Journal.Rows
    $source = Get-LiveViewerDisplayOne @($rows | Where-Object {
        $_.kind -ceq 'laneCommit' -and $_.tick -eq $sourceTick -and $_.snapshotStatus -ceq 'observed' -and $_.snapshot
    }) 'D29 anchor source commit'
    $null = Get-LiveViewerDisplayInteger $source.tick 'native anchor source'

    $roles = @{}
    $roles.A = Get-LiveD29BoundRole $Run $rows $Recipients.A 'A'
    $roles.B = Get-LiveD29BoundRole $Run $rows $Recipients.B 'B' $roles.A
    $b = $roles.B
    foreach ($bound in $roles.Values) {
        if (@($rows | Where-Object {
            $_.kind -ceq 'retiredPeer' -and $_.epoch -eq $bound.Epoch -and
            (Get-LiveViewerDisplayInteger $_.tick 'original recipient retirement') -le $anchor + 1469
        }).Count) { throw 'D29 original recipient retired before the final display sample' }
    }
    $expect = @(
        @{Step='hidePosition';Signal='position-hidden';Wake=1240;Prior=1214;Fence=1280;X=-90;Hits=2;BX=-90;BHits=2}
        @{Step='hideContact';Signal='contact-hidden';Wake=1320;Prior=1294;Fence=1360;X=-80;Hits=2;BX=0;BHits=2}
        @{Step='restore';Signal='grants-restored';Wake=1400;Prior=1376;Fence=1440;X=-60;Hits=3;BX=-60;BHits=0}
    )
    if ((Get-LiveViewerDisplayInteger $Schedule.SchemaVersion 'D29 schedule schema') -ne 1 -or
        $Schedule.Mode -cne 'Full' -or $Schedule.Transitions.Count -ne 3) { throw 'D29 authored schedule differs' }
    $decisions = @($rows | Where-Object kind -CEQ viewerDisplayScheduled)
    $outcomes = @($rows | Where-Object kind -CEQ viewerDisplay)
    if ($decisions.Count -ne 3 -or $outcomes.Count -ne 3) { throw 'D29 needs exactly three decisions and outcomes' }
    $previousApplied = $b.BaselinePublication
    $accepted = @(for ($i = 0; $i -lt 3; $i++) {
        $case = $expect[$i]
        $scheduleRow = $Schedule.Transitions[$i]
        if ($scheduleRow.Step -cne $case.Step -or
            (Get-LiveViewerDisplayInteger $scheduleRow.WakeOffset 'authored wake offset') -ne $case.Wake) {
            throw 'D29 authored request differs'
        }
        $decision = $decisions[$i]
        $outcome = $outcomes[$i]
        foreach ($field in 'player','admissionSequence','anchorTick','stagedAfterTick','targetTick') {
            $null = Get-LiveViewerDisplayInteger $decision[$field] "D29 decision $field"
        }
        if ($decision.step -cne $case.Step -or $decision.player -ne $b.Player -or
            $decision.admissionSequence -ne $b.AdmissionSequence -or $decision.anchorTick -ne $anchor -or
            $decision.stagedAfterTick -ne $anchor + $case.Wake -or
            $decision.targetTick -ne $decision.stagedAfterTick + 1 -or $decision.targetTick -ge $anchor + $case.Fence -or
            $decision.sequence -le $previousApplied -or $outcome.sequence -le $decision.sequence) {
            throw 'D29 native decision differs from the original scheduled transition'
        }
        $priorTick = $anchor + $case.Prior
        $prior = Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $priorTick }) 'D29 prior Host checkpoint'
        $wake = Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'laneCommit' -and $_.tick -eq $decision.stagedAfterTick }) 'D29 committed wake tick'
        $null = Get-LiveViewerDisplayInteger $prior.tick 'D29 prior native tick'
        $null = Get-LiveViewerDisplayInteger $wake.tick 'D29 wake native tick'
        if ($prior.snapshotStatus -cne 'observed' -or $prior.snapshot.owner -ne $b.Player -or $prior.snapshot.bodyId -ne $body -or
            $wake.snapshotStatus -cne 'observed' -or !$wake.snapshot -or
            (Get-LiveViewerDisplayInteger $wake.snapshot.bodyId 'wake body') -ne $body -or
            $prior.sequence -ge $wake.sequence -or $wake.sequence -ge $decision.sequence) {
            throw 'D29 prior checkpoint or committed wake chronology differs'
        }
        Assert-LiveViewerDisplaySnapshot $prior.snapshot $prior.snapshot $case.X $case.Hits $false
        foreach ($role in 'A','B') {
            $bound = $roles[$role]
            $pub = Get-LiveViewerDisplayOne @($rows | Where-Object {
                $_.kind -ceq 'publishState' -and $_.tick -eq $priorTick -and $_.peer -eq $bound.Peer -and $_.epoch -eq $bound.Epoch
            }) "$role D29 prior publication"
            Assert-LiveViewerDisplayPublishOrder $pub $prior
            $sample = $Recipients[$role].Observations.snapshots[[string]$priorTick]
            if ($pub.sequence -ge $wake.sequence -or
                (Get-LiveViewerDisplayInteger $sample.tick "$role prior confirmation tick") -ne $priorTick -or
                (Get-LiveViewerDisplayInteger $sample.epoch "$role prior confirmation epoch") -ne $bound.Epoch -or
                (Get-LiveViewerDisplayInteger $sample.line "$role prior confirmation line") -le $bound.BaselineLine) {
                throw "D29 $role prior confirmation differs"
            }
            $x = if ($role -ceq 'A') { $case.X } else { $case.BX }
            $hits = if ($role -ceq 'A') { $case.Hits } else { $case.BHits }
            Assert-LiveViewerDisplaySnapshot $pub.state $prior.snapshot $x $hits $false
            Assert-LiveViewerDisplaySnapshot $sample $prior.snapshot $x $hits $true
        }
        $appliedCommit = Get-LiveViewerDisplayOne @($rows | Where-Object {
            $_.kind -ceq 'laneCommit' -and $_.tick -eq $decision.targetTick
        }) 'D29 application tick commit'
        $null = Get-LiveViewerDisplayInteger $appliedCommit.tick 'D29 applied native tick'
        if ($appliedCommit.sequence -le $decision.sequence -or
            $appliedCommit.snapshotStatus -cne 'observed' -or !$appliedCommit.snapshot -or
            (Get-LiveViewerDisplayInteger $appliedCommit.snapshot.bodyId 'application body') -ne $body) {
            throw 'D29 application tick lacks a committed observation'
        }
        Assert-LiveViewerDisplayPublishOrder $outcome $appliedCommit
        $previousApplied = $outcome.sequence
        @{
            Accepted=$true; Signal=$case.Signal; SourceOrdinal=$decision.sequence; Tick=$decision.targetTick
            RunId=$Run.RunId; SessionId=$Run.SessionId; HostProcess=$Run.HostProcess; Player=$b.Player; AnchorTick=$anchor
        }
    })

    $binding = @{
        RunId=$Run.RunId; SessionId=$Run.SessionId; HostProcess=$Run.HostProcess
        WorkerProcess=$Run.WorkerProcess; AnchorTick=$anchor; BodyId=$body; Roles=$roles
    }
    $result = Confirm-LiveViewerDisplay -Binding $binding -Journal $Journal -Accepted $accepted -Recipients $Recipients -WorkerJoin $WorkerJoin
    @{ Scope=$result.Scope; AnchorSourceSequence=$source.sequence; Roles=$roles; Accepted=$accepted; Result=$result }
}
