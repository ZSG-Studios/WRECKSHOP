function Get-LiveOfflineLocalWindow($Plan, [long] $AnchorTick) {
    $starts = @($Plan.Steps | Where-Object Action -CEQ 'Start')
    $stops = @($Plan.Steps | Where-Object Action -CEQ 'Stop')
    if ($Plan.Mode -cne 'OfflineLocal' -or $Plan.AnchorTick -ne $AnchorTick -or $Plan.BeforeB -cne 'offline-a-owned' -or
        $Plan.BlankSteps.Count -or $Plan.ProtectedControls.Count -or
        @($Plan.Steps | Where-Object { $_.Action -cnotin @('Start','Wait','Stop') -or $_.Role -cnotin @('Host','A','B') }).Count -or
        ($starts.Role -join '|') -cne 'Host|A|B' -or ($stops.Role -join '|') -cne 'B|A|Host' -or
        @($starts | Where-Object { $_.Role -cne 'Host' -and
            ($_.Attempt -ne 1 -or !$_.Script -or $_.ScriptSha256 -cnotmatch '\A[0-9A-F]{64}\z') }).Count -or
        @($stops | Where-Object Mode -CNE 'Clean').Count) { throw 'Offline local plan does not use only the ordinary Host, A and B lifecycle' }

    $targets = [ordered]@{'offline-a-owned'=184; 'offline-missing'=817; 'offline-b-refused'=850}
    foreach ($offset in 812..816) { $targets["offline-accepted-$offset"] = $offset }
    foreach ($name in $targets.Keys) {
        $selector = $Plan.Signals[$name]
        $role = if ($name -ceq $Plan.BeforeB) { 'A' } else { 'Host' }
        if ($selector.Kind -cne 'ConfirmedTick' -or $selector.SourceRole -cne $role -or
            $selector.Tick -ne ($AnchorTick + $targets[$name])) { throw "Offline local plan has an unexpected $name selector" }
    }
    $aBaseline = $Plan.Signals['offline-a-baseline']
    $baseline = $Plan.Signals['offline-b-baseline']
    $settled = $Plan.Signals['offline-settled']
    if ($aBaseline.Kind -cne 'FirstBaseline' -or $aBaseline.SourceRole -cne 'A' -or $aBaseline.Attempt -ne 1 -or
        $aBaseline.ByTick -ne ($AnchorTick + 20) -or
        $baseline.Kind -cne 'FirstBaseline' -or $baseline.SourceRole -cne 'B' -or $baseline.Attempt -ne 1 -or
        $baseline.ByTick -ne ($AnchorTick + 784) -or $settled.Kind -cne 'ConfirmedTick' -or
        $settled.SourceRole -cne 'Host' -or $settled.Tick -ne ($AnchorTick + 856)) {
        throw 'Offline local plan lacks the fixed B baseline and later settled checkpoint'
    }
    [ordered]@{
        gate='offline-local-same-rules'; anchorTick=$AnchorTick; holdingTick=$AnchorTick+184
        baselineByTick=$baseline.ByTick; firstMoveTick=$AnchorTick+812; lastMoveTick=$AnchorTick+816
        missingTick=$AnchorTick+817; refusedTick=$AnchorTick+850; settledTick=$settled.Tick
        sendLeadTicks=6; independentEvidence='pending input, worker, recipient and cue comparison'
    }
}

function Read-LiveOfflineLocalInputs([string[]] $Lines, $Record, $Baseline, $Window, [switch] $Complete) {
    $role = $Record.role
    if ($role -cnotin @('A','B') -or $Record.attempt -ne 1 -or !$Record.identity -or !$Record.baselineEpoch -or
        $Baseline.role -cne $role -or $Baseline.attempt -ne $Record.attempt -or $Baseline.process -ne $Record.identity -or
        $Baseline.log -cne $Record.log -or $Baseline.epoch -ne $Record.baselineEpoch -or $Baseline.line -lt 1) {
        throw "Offline local $role input evidence lacks its bound first baseline"
    }

    $targets = if ($role -ceq 'A') {
        @($Window.anchorTick + 30) + @($Window.firstMoveTick..$Window.lastMoveTick)
    } else { @($Window.refusedTick) }
    $offers = [Collections.Generic.List[object]]::new()
    $outcomes = @{}
    $requests = [Collections.Generic.HashSet[long]]::new()
    $cues = [Collections.Generic.List[object]]::new()
    $confirmed = $null
    $confirmedLine = 0
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        $lineNumber = $index + 1
        if ($line -cmatch '^client_observation ') {
            $sample = Read-LiveTick $line $false
            if (!$sample -or $sample.epoch -ne $Baseline.epoch -or
                ($sample.baseline -and ($lineNumber -ne $Baseline.line -or $sample.tick -ne $Baseline.tick)) -or
                (!$sample.baseline -and (!$confirmed -or $sample.tick -le $confirmed.tick))) {
                if (!$sample -and !$Complete -and $lineNumber -eq $Lines.Count) { return }
                throw "Offline local $role confirmation stream disagrees with its baseline"
            }
            $confirmed = $sample
            $confirmedLine = $lineNumber
        } elseif ($line -cmatch '^client_input ') {
            if ($line -cnotmatch '\Aclient_input local_us=[0-9]+ epoch=([0-9]+) sequence=([0-9]+) confirmed_tick=([0-9]+) target_tick=([0-9]+) action=(\w+)\z') {
                if (!$Complete -and $lineNumber -eq $Lines.Count) { return }
                throw "Offline local $role offer row is malformed"
            }
            $epoch = [long]$Matches[1]
            $sequence = [long]$Matches[2]
            $sent = [long]$Matches[3]
            $target = [long]$Matches[4]
            $action = $Matches[5]
            $expectedAction = if ($role -ceq 'A' -and !$offers.Count) { 'take' } else { 'right' }
            if ($offers.Count -ge $targets.Count -or $epoch -ne $Baseline.epoch -or $sequence -ne $offers.Count + 1 -or
                $target -ne $targets[$offers.Count] -or $action -cne $expectedAction) {
                throw "Offline local $role offer disagrees with the predeclared ordinary input"
            }
            $eligible = $target - $Window.sendLeadTicks
            if ($sent -lt $eligible -or $sent -ge $target -or !$confirmed -or $confirmed.tick -ne $sent) {
                throw "Offline local $role offer lacks a prior confirmation in its eligibility window"
            }
            $offers.Add([ordered]@{
                epoch=$epoch; sequence=$sequence; action=$action; eligibilityTick=$eligible; sentTick=$sent
                target=$target; actualLeadTicks=$target-$sent; exactSix=($sent -eq $eligible)
                confirmationLine=$confirmedLine; offerLine=$lineNumber
            })
        } elseif ($line -cmatch '^client_outcome ') {
            if ($line -cnotmatch '\Aclient_outcome local_us=[0-9]+ epoch=([0-9]+) sequence=([0-9]+) settled_through=([0-9]+) tick=([0-9]+) request_id=([0-9]+) refusal=(None|Some\("[^"]+"\))\z') {
                if (!$Complete -and $lineNumber -eq $Lines.Count) { return }
                throw "Offline local $role outcome row is malformed"
            }
            $epoch = [long]$Matches[1]
            $sequence = [long]$Matches[2]
            $frontier = [long]$Matches[3]
            $tick = [long]$Matches[4]
            $request = [long]$Matches[5]
            $reason = $Matches[6]
            if ($epoch -ne $Baseline.epoch -or $sequence -lt 1 -or $sequence -gt $offers.Count) {
                throw "Offline local $role outcome has no preceding bound offer"
            }
            $offer = $offers[$sequence - 1]
            $moves = $role -ceq 'A' -and $offer.action -ceq 'right'
            $expectedReason = if ($role -ceq 'B') { 'Some("NotOwner")' } else { 'None' }
            if ($tick -ne $offer.target -or $frontier -lt $sequence -or $reason -cne $expectedReason -or
                ($moves -and !$request) -or (!$moves -and $request)) {
                throw "Offline local $role outcome disagrees with the fixed target or settlement"
            }
            if ($outcomes.ContainsKey($sequence)) {
                $prior = $outcomes[$sequence]
                if ($request -ne $prior.requestId -or $frontier -lt $prior.frontier) {
                    throw "Offline local $role repeated outcome conflicts with the recorded settlement"
                }
                $prior.frontier = $frontier
                $prior.repeatOutcomeLines.Add($lineNumber)
            } else {
                if ($moves -and !$requests.Add($request)) { throw 'Offline local A settlements reused a movement request' }
                $outcomes[$sequence] = @{
                    requestId=$request; tick=$tick; refusal=$reason; frontier=$frontier; outcomeLine=$lineNumber
                    repeatOutcomeLines=[Collections.Generic.List[int]]::new()
                }
            }
        } elseif ($Complete -and $line -cmatch '^client_cue ') {
            if ($line -cnotmatch '\Aclient_cue local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) id=([0-9]+)\z' -or
                [long]$Matches[1] -ne $Baseline.epoch -or $lineNumber -le $Baseline.line) {
                throw "Offline local $role cue is malformed or unbound"
            }
            $cues.Add(@{tick=[long]$Matches[2]; id=[long]$Matches[3]; line=$lineNumber})
        }
    }
    if ($offers.Count -ne $targets.Count -or $outcomes.Count -ne $targets.Count) {
        if ($Complete) { throw "Offline local $role is missing a planned offer or exact settlement" }
        return
    }
    foreach ($offer in $offers) {
        $outcome = $outcomes[$offer.sequence]
        $offer.requestId = $outcome.requestId
        $offer.settledTick = $outcome.tick
        $offer.refusal = $outcome.refusal
        $offer.settledThrough = $outcome.frontier
        $offer.outcomeLine = $outcome.outcomeLine
        $offer.repeatOutcomeLines = $outcome.repeatOutcomeLines.ToArray()
    }
    @{
        process=$Record.identity; role=$role; attempt=$Record.attempt; log=$Record.log; epoch=$Baseline.epoch
        offers=$offers.ToArray(); cues=$cues.ToArray(); exactSix=(@($offers | Where-Object { !$_.exactSix }).Count -eq 0)
    }
}

function Get-LiveOfflineLocalClientInputs($Context, $Record, [switch] $Complete) {
    $signal = 'offline-{0}-baseline' -f $Record.role.ToLowerInvariant()
    $baseline = @($Context.phases | Where-Object signal -CEQ $signal)
    if ($baseline.Count -ne 1) { throw "Offline local $($Record.role) has no unique observed baseline" }
    $path = Join-Path $Context.paths.logs $Record.log
    Read-LiveOfflineLocalInputs @(Get-Content -LiteralPath $path) $Record $baseline[0] $Context.offlineLocal -Complete:$Complete
}

function Wait-LiveOfflineLocalRefusal($Context) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 30) {
        Assert-LiveTime $Context
        $a = Get-LiveOfflineLocalClientInputs $Context $Context.active.A.record
        $b = Get-LiveOfflineLocalClientInputs $Context $Context.active.B.record
        if ($a -and $b) {
            $Context.offlineLocal.inputs = @{A=$a; B=$b; exactSix=($a.exactSix -and $b.exactSix)}
            $offer = $b.offers[0]
            return @{
                process=$b.process; role=$b.role; attempt=$b.attempt; log=$b.log; epoch=$b.epoch
                sequence=$offer.sequence; offerLine=$offer.offerLine; outcomeLine=$offer.outcomeLine
                eligibilityTick=$offer.eligibilityTick; sentTick=$offer.sentTick; actualLeadTicks=$offer.actualLeadTicks
                exactSix=$offer.exactSix; tick=$offer.target; reason='NotOwner'; requestId=$offer.requestId
            }
        }
        Start-Sleep -Milliseconds 100
    }
    throw 'Offline local planned offers and exact settlements were not observed'
}

function Confirm-LiveOfflineLocalAuthority($Context, $Plan) {
    $window = $Context.offlineLocal
    $commits = $Context.offlineLocalCommits
    $hostRecord = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ 'Host')[0]
    $b = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ 'B')[0]
    $baseline = @($Context.phases | Where-Object signal -CEQ 'offline-b-baseline')
    $settled = @($Context.phases | Where-Object signal -CEQ 'offline-settled')
    if ($baseline.Count -ne 1 -or $baseline[0].process -ne $b.identity -or
        $baseline[0].tick -lt $window.holdingTick -or $baseline[0].tick -gt $window.baselineByTick -or
        $settled.Count -ne 1 -or $settled[0].process -ne $hostRecord.identity -or $settled[0].tick -ne $window.settledTick -or
        $window.refusal.process -ne $b.identity -or !$Context.offlineLocalPlayerA) {
        throw 'Offline local custody lacks the observed B, refusal or settled host coordinates'
    }
    if ($Context.offlineLocalLateEffect) { throw "Offline local authority observed an effect after settlement at tick $($Context.offlineLocalLateEffect)" }

    $requestIds = [Collections.Generic.HashSet[long]]::new()
    $accepted = [Collections.Generic.List[object]]::new()
    $first = $commits[[string]$window.holdingTick]
    $a = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ 'A')[0]
    $aInputs = Get-LiveOfflineLocalClientInputs $Context $a -Complete
    $bInputs = Get-LiveOfflineLocalClientInputs $Context $b -Complete
    $moveOffers = @($aInputs.offers | Where-Object action -CEQ 'right')
    $beginTick = $window.firstMoveTick + 3
    $cueTick = $window.firstMoveTick + 4
    $prior = -100
    $priorRevision = $null
    for ($tick = $window.holdingTick; $tick -le $window.settledTick; $tick++) {
        $row = $commits[[string]$tick]
        $moving = $tick -ge $window.firstMoveTick -and $tick -le $window.lastMoveTick
        $expectedX = if ($moving) { $prior + 10 } else { $prior }
        $expectedHits = if ($tick -ge $beginTick) { 1 } else { 0 }
        if (!$row -or !$row.ContainsKey('requestId') -or !$row.ContainsKey('committedDirection')) {
            throw "Offline local lane commit lacks explicit movement fields at tick $tick"
        }
        $request = $row.requestId
        $direction = $row.committedDirection
        if (($moving -and (($request -isnot [int] -and $request -isnot [long]) -or $request -le 0 -or
            ($direction -isnot [int] -and $direction -isnot [long]) -or $direction -ne 1)) -or
            (!$moving -and ($null -ne $request -or $null -ne $direction))) {
            throw "Offline local lane commit has an unexpected movement request or direction at tick $tick"
        }
        if (!$row.snapshot.bodyId -or $row.snapshotStatus -cne 'observed' -or
            $row.snapshot.bodyId -ne $first.snapshot.bodyId -or $row.snapshot.owner -ne $Context.offlineLocalPlayerA -or
            $row.snapshot.positionMm.Count -ne 3 -or $row.snapshot.positionMm[0] -ne $expectedX -or
            $null -eq $row.beforeXMm -or $row.beforeXMm -ne $prior -or $row.afterXMm -ne $expectedX -or
            $null -eq $row.snapshot.revision -or $null -eq $row.snapshot.contacts -or
            $row.snapshot.contacts -ne $expectedHits -or $row.began -isnot [bool] -or
            $row.began -ne ($tick -eq $beginTick) -or
            ($moving -and (!$requestIds.Add($request) -or $row.snapshot.revision -le $priorRevision)) -or
            (!$moving -and $null -ne $priorRevision -and $row.snapshot.revision -ne $priorRevision)) {
            throw "Offline local authoritative state disagrees or is missing at tick $tick"
        }
        if ($moving) {
            $offer = $moveOffers[$accepted.Count]
            if ($offer.target -ne $tick -or $offer.requestId -ne $request) {
                throw "Offline local A outcome does not match the movement request at tick $tick"
            }
            $accepted.Add(@{tick=$tick; requestId=$request; committedDirection=$direction; sequence=$row.sequence})
        }
        $prior = $expectedX
        $priorRevision = $row.snapshot.revision
    }
    $cues = @($Context.offlineLocalCues)
    if ($cues.Count -ne 1 -or !$cues[0].id -or $cues[0].tick -ne $cueTick) {
        throw 'Offline local authority did not observe exactly one acknowledged cue at the frozen tick'
    }
    foreach ($inputEvidence in $aInputs,$bInputs) {
        if ($inputEvidence.cues.Count -ne 1 -or $inputEvidence.cues[0].id -ne $cues[0].id -or
            $inputEvidence.cues[0].tick -ne $cueTick) {
            throw "Offline local $($inputEvidence.role) did not observe the one matching acknowledged cue"
        }
    }
    $aSample = Read-LiveEarlyClientSample $Context 'offline-a-owned' $Plan.Expected['offline-a-owned']
    $bSample = Read-LiveEarlyClientSample $Context 'offline-b-baseline' $Plan.Expected['offline-b-baseline'] -FirstBaseline
    foreach ($sample in $aSample,$bSample) {
        $snapshot = $commits[[string]$sample.tick].snapshot
        if (!$snapshot -or [string]$snapshot.bodyId -cne $sample.bodyId -or
            ($snapshot.positionMm -join '|') -cne ($sample.positionMm -join '|') -or
            [string]$snapshot.owner -cne $sample.owner -or $snapshot.revision -ne $sample.revision -or $snapshot.contacts -ne $sample.contacts) {
            throw "Offline local initial ownership or B baseline disagrees at tick $($sample.tick)"
        }
    }
    @{
        hostProcess=$hostRecord.identity; log=$hostRecord.authority; firstSequence=$first.sequence
        lastSequence=$commits[[string]$window.settledTick].sequence
        accepted=$accepted.ToArray(); finalXmm=$prior
        cue=@{id=$cues[0].id; tick=$cues[0].tick; sequence=$cues[0].sequence}
        inputs=@{A=$aInputs; B=$bInputs; exactSix=($aInputs.exactSix -and $bInputs.exactSix)}
        holdingSample=$aSample; firstBaseline=$bSample
    }
}
