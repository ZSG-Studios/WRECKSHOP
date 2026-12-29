function ConvertTo-LiveDisplayPlanCanonical($Value) {
    if ($Value -is [Collections.IDictionary]) {
        $map=[ordered]@{}
        foreach ($key in ($Value.Keys | Sort-Object -CaseSensitive)) {
            $map[$key]=ConvertTo-LiveDisplayPlanCanonical $Value[$key]
        }
        return $map
    }
    if ($Value -is [array]) {
        return ,@(foreach ($item in $Value) { ConvertTo-LiveDisplayPlanCanonical $item })
    }
    return ,$Value
}

function New-LiveSplitFullDisplayReviewPlan([hashtable] $OriginalPlan, [long] $AnchorTick) {
    $schedule = New-LiveFullDisplaySchedule $OriginalPlan $AnchorTick
    $legacy = @($OriginalPlan.Steps | Where-Object Action -CEQ 'Control')
    if (($legacy.Control -join '|') -cne 'addon-disabled|movement-denied|position-hidden|contact-hidden|grants-restored|expired-generation|bad-second-command|bad-worker-reply|worker-interrupted|fresh-worker-control' -or
        ($OriginalPlan.ProtectedControls -join '|') -cne ($legacy.Control -join '|')) {
        throw 'Full display split requires the independently reconstructed original ten controls'
    }
    $restoration = $legacy[4].Clone()
    $restoration.BeforeTick = $schedule.Requests[0].BeforeTick
    $rebuilt = $OriginalPlan.Clone()
    $rebuilt.Steps = @(
        foreach ($step in $OriginalPlan.Steps) {
            if ($step.Action -cne 'Control' -or $step.Control -cnotin 'position-hidden','contact-hidden','grants-restored') {
                $step
            } elseif ($step.Control -ceq 'position-hidden') {
                $restoration
            }
        }
    )
    $rebuilt.ProtectedControls = @($rebuilt.Steps | Where-Object Action -CEQ 'Control' | ForEach-Object Control)
    $rebuilt.D29Exercise = 'FullDisplay'
    $rebuilt.FullDisplay = $schedule
    $rebuilt
}

function Open-LiveFullDisplayReview($Launcher, $Receipt, $Plan, $Review) {
    if (!$Review -and !$Plan.Contains('FullDisplay')) { return }
    if ($Launcher.mode -isnot [string] -or $Launcher.mode -cne 'Full' -or
        $Receipt.mode -isnot [string] -or $Receipt.mode -cne 'Full' -or !$Review -or
        $Review.PlanBytes -isnot [byte[]] -or $Review.PlanSha256 -isnot [string] -or
        $Review.PlanSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Launcher.materializedPlanSha256 -isnot [string] -or $Receipt.materializedPlanSha256 -isnot [string] -or
        $Review.OriginalPlan -isnot [hashtable] -or $Review.OriginalPlan.ContainsKey('FullDisplay') -or
        !$Plan.Contains('FullDisplay')) { throw 'Missing independently reviewed closed Full display intake' }
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Review.PlanBytes))
    if ($hash -cne $Review.PlanSha256 -or $hash -cne $Launcher.materializedPlanSha256 -or
        $hash -cne $Receipt.materializedPlanSha256) { throw 'Full display plan bytes differ from the independent pin' }

    $split = $Review.Contains('ControlExercise') -or $Plan.Contains('D29Exercise')
    if ($split) {
        if ($Review.ControlExercise -isnot [string] -or $Review.ControlExercise -cne 'FullDisplay' -or
            $Plan.D29Exercise -isnot [string] -or $Plan.D29Exercise -cne 'FullDisplay') {
            throw 'Unexpected reviewed Full display control exercise'
        }
        $rebuilt = New-LiveSplitFullDisplayReviewPlan $Review.OriginalPlan $Launcher.anchorTick
    } else {
        $rebuilt = $Review.OriginalPlan.Clone()
        $rebuilt.FullDisplay = New-LiveFullDisplaySchedule $rebuilt $Launcher.anchorTick
    }
    $actual = [Text.UTF8Encoding]::new($false, $true).GetString($Review.PlanBytes) |
        ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
    if ($actual -isnot [Collections.IDictionary]) { throw 'Expected one closed Full display plan object' }
    $independent = ConvertTo-LiveDisplayPlanCanonical $rebuilt | ConvertTo-Json -Compress -Depth 32
    $original = ConvertTo-LiveDisplayPlanCanonical $actual | ConvertTo-Json -Compress -Depth 32
    $intake = ConvertTo-LiveDisplayPlanCanonical $Plan | ConvertTo-Json -Compress -Depth 32
    if ($independent -cne $original -or $intake -cne $original) {
        throw 'Full display independently reconstructed plan differs'
    }
    # Native binding uses the original 46 steps. The selected plan and byte pin
    # still describe the exact execution (44 steps for split FullDisplay).
    $bindingPlan = $Review.OriginalPlan.Clone()
    $bindingPlan.FullDisplay = $rebuilt.FullDisplay
    @{
        PlanSha256=$hash
        Plan=$rebuilt
        BindingPlan=$bindingPlan
        SplitDisplay=[bool]$split
        Application=$Review.Application
        Schedule=@{
            SchemaVersion=1; Mode='Full'
            Transitions=@(foreach ($request in $rebuilt.FullDisplay.Requests) {
                @{Step=$request.Step.Substring(0,1).ToLowerInvariant()+$request.Step.Substring(1)
                  WakeOffset=$request.WakeTick-$Launcher.anchorTick}
            })
        }
    }
}

function Assert-LiveFullDisplayRow($Row, $Review) {
    if (!$Review) { throw 'Viewer display row outside independently reviewed Full' }
    if ($Row.kind -isnot [string]) { throw 'Unexpected Full display observation kind' }
    if ($Row.kind -ceq 'viewerDisplaySettings') {
        foreach ($field in 'sequence','tick','admissionSequence','anchorSourceSequence','viewer','anchorTick','bPeer','bEpoch') {
            Assert-ObservationNumber $Row[$field] "display settings $field" 1
        }
        if ($Row.result -isnot [string] -or $Row.result -cne 'accepted' -or $Row.Contains('reason') -or
            $Row.sourceSha256 -isnot [string] -or $Row.sourceSha256 -notmatch '\A[0-9a-f]{64}\z' -or
            $Row.scenarioSha256 -isnot [string] -or $Row.scenarioSha256 -notmatch '\A[0-9a-f]{64}\z') {
            throw 'Native Full display settings acceptance is missing, refused or malformed'
        }
        foreach ($field in 'triggerTicks','fences') {
            if ($Row[$field] -isnot [array] -or $Row[$field].Count -ne 3) { throw "Invalid native display settings $field" }
            foreach ($value in $Row[$field]) { Assert-ObservationNumber $value "display settings $field" 1 }
        }
        return
    }
    $fields = switch -CaseSensitive ($Row.kind) {
        viewerDisplayScheduled { 'player','anchorTick','admissionSequence','stagedAfterTick','targetTick' }
        viewerDisplay { 'player','anchorTick','targetTick','tick' }
        default { throw 'Unexpected Full display observation kind' }
    }
    foreach ($field in $fields) { Assert-ObservationNumber $Row[$field] "display $field" 1 }
    if ($Row.step -isnot [string] -or $Row.step -cnotin 'hidePosition','hideContact','restore' -or
        ($Row.kind -ceq 'viewerDisplay' -and ($Row.outcome -isnot [string] -or $Row.outcome -cnotin 'applied','missed'))) {
        throw 'Invalid native Full display observation'
    }
}

function New-LiveFullDisplayRecipient($Header, $Rows, $Data, $Record, $Launcher) {
    $footer = $Rows[-1]
    if ($Rows.Count -lt 3 -or $footer.kind -cne 'end' -or $Header.kind -cne 'capture') {
        throw 'Missing original closed client timing capture'
    }
    $samples = $Rows[1..($Rows.Count-2)]
    if (@($samples | Where-Object { $_.kind -cnotin 'frame','link' }).Count) {
        throw 'Unexpected original client timing observation'
    }
    Assert-ObservationSequence $samples $footer.attempted $footer.written $footer.droppedRecords
    @{
        Header=$Header; Log=$Record.log; RunId=$Launcher.sessionId; SessionId=$Launcher.sessionId
        Process=$Record.identity; Complete=$true; Dropped=$footer.droppedRecords; Observations=$Data
    }
}

function Confirm-LiveFullDisplaySettingsEvidence($Application, $Binding, $Journal) {
    if ($Application -isnot [Collections.IDictionary] -or !$Application.Event -or
        !$Application.Request -or !$Application.AuthorityHeader) {
        throw 'Missing independently reviewed Full settings application'
    }
    $row = Get-LiveViewerDisplayOne @($Journal.Rows | Where-Object kind -CEQ viewerDisplaySettings) 'native Full settings acceptance'
    Assert-LiveFullDisplayRow $row $Application
    if ($Binding.Sources.AnchorLeadTicks -ne 2700) { throw 'Native Full display requires the original 2700-tick anchor lead' }
    $expected = New-LiveFullDisplayApplicationRequest $Binding $Application.ScenarioSha256
    $expectedText = ConvertTo-LiveDisplayPlanCanonical $expected | ConvertTo-Json -Compress -Depth 12
    $reviewedText = ConvertTo-LiveDisplayPlanCanonical $Application.Request | ConvertTo-Json -Compress -Depth 12
    if ($reviewedText -cne $expectedText) { throw 'Reviewed Full request differs from the original B and anchor sources' }

    $evidence = Confirm-LiveFullDisplayApplicationEvent $Application.Request $Application.RequestSha256 $Application.AuthorityHeader $Application.Event
    $null = Confirm-LiveFullDisplayApplicationEvent $Application.Request $Application.RequestSha256 $Journal.Header $Application.Event
    $event = $evidence.Event
    $actual = $evidence.Accepted
    if ($row.sequence -ne $event.sequence -or $row.tick -ne $event.tick -or
        $row.admissionSequence -ne $event.admissionSequence -or $row.anchorSourceSequence -ne $event.anchorSourceSequence -or
        $row.sourceSha256.ToUpperInvariant() -cne $event.requestSha256 -or
        $row.scenarioSha256.ToUpperInvariant() -cne $event.scenarioSha256 -or
        $row.viewer -ne $actual.viewer_b -or $row.anchorTick -ne $actual.anchor -or
        $row.bPeer -ne $expected.admission.peer -or $row.bEpoch -ne $expected.admission.epoch -or
        ($row.triggerTicks -join '|') -cne ($actual.trigger_ticks -join '|') -or
        ($row.fences -join '|') -cne ($actual.fences -join '|')) {
        throw 'Native Full display settings differ from the independently reviewed verdict'
    }
    if ($row.sequence -le $Binding.Audiences.B.BaselinePublication -or $row.tick -lt $Binding.Audiences.B.BaselineTick -or
        @($Journal.Rows | Where-Object {
            $_.kind -cin 'viewerDisplayScheduled','viewerDisplay' -and $_.sequence -le $row.sequence
        }).Count) {
        throw 'Native Full display settings do not precede scheduling after original B baseline'
    }
    [ordered]@{ Native=$row; Event=$event; Accepted=$actual }
}

function Confirm-LiveFullDisplayTrace($Opened, $Launcher, $Journal, $Records, $Recipients, $Completions) {
    $cueWorkers = @($Completions | Where-Object {
        $_.validatedWorkerReply.contact -and $_.exchange.tick -gt $Launcher.anchorTick+1361 -and
        $_.exchange.tick -le $Launcher.anchorTick+1376
    })
    if ($cueWorkers.Count -ne 1) { throw 'Missing or ambiguous independently validated display worker lineage' }
    $base = Get-LiveViewerDisplayOne @($Journal.Rows | Where-Object {
        $_.kind -ceq 'laneCommit' -and $_.tick -eq $Launcher.anchorSourceTick
    }) 'original Full base commit'
    $roles = @{}
    foreach ($role in 'A','B') {
        $record = $Records[$role]
        $roles[$role] = @{Role=$record.role; Attempt=$record.attempt; Process=$record.identity
            Log=$record.log; BaselineEpoch=$record.baselineEpoch}
    }
    $run = @{
        Mode=$Launcher.mode; RunId=$Launcher.sessionId; SessionId=$Launcher.sessionId
        HostProcess=$Records.Host.identity; WorkerProcess=$cueWorkers[0].workerProcess; BodyId=$base.snapshot.bodyId
        AnchorTick=$Launcher.anchorTick; AnchorSourceTick=$Launcher.anchorSourceTick; AnchorLeadTicks=$Launcher.anchorLeadTicks
        Roles=$roles; Phases=$Launcher.phases
    }
    $inputs = @{Run=$run;Journal=$Journal;Recipients=$Recipients;WorkerJoin=@{completions=$cueWorkers};Schedule=$Opened.Schedule}
    # Bind the original audiences as they were when native settings were accepted.
    Assert-LiveD29Journal $run $Journal
    $footer = $Journal.Footer
    Assert-ObservationSequence $Journal.Rows $footer.attempted $footer.written $footer.droppedRecords
    $settingsRow = Get-LiveViewerDisplayOne @($Journal.Rows | Where-Object kind -CEQ viewerDisplaySettings) 'native Full settings acceptance'
    $bindingJournal = @{
        Header = $Journal.Header
        Rows = @($Journal.Rows | Where-Object { $_.sequence -lt $settingsRow.sequence })
    }
    $binding = New-LiveFullDisplayBinding $run $bindingJournal $Recipients $Opened.BindingPlan
    $settings = Confirm-LiveFullDisplaySettingsEvidence $Opened.Application $binding $Journal
    @{ PlanSha256=$Opened.PlanSha256; Settings=$settings; Numeric=(Confirm-LiveD29PublicCapture @inputs) }
}

function Read-LiveAddonDenialSource($Directory, $Name, $Pins) {
    if ($Name -isnot [string] -or $Name -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]{0,127}\z' -or $Name.EndsWith('.') -or
        $Pins[$Name] -isnot [string] -or $Pins[$Name] -cnotmatch '\A[0-9A-F]{64}\z') {
        throw 'Missing independently pinned AddonDenial source'
    }
    $path = Join-Path $Directory $Name
    if ((Get-FileHash -LiteralPath $path).Hash -cne $Pins[$Name]) { throw 'AddonDenial source digest differs' }
    $lines = @(Read-ObservationLog $Directory $Name)
    if ((Get-FileHash -LiteralPath $path).Hash -cne $Pins[$Name]) { throw 'AddonDenial source changed during read' }
    $lines
}

function Join-LiveAddonDenialReply($Exchange, $Journal, $WorkerRows, $WorkerEnd) {
    $matches = @($WorkerRows | Where-Object requestId -CEQ ([string]$Exchange.requestId))
    $replies = @($Journal | Where-Object {
        $_.kind -ceq 'validatedWorkerReply' -and $_.requestId -eq $Exchange.requestId -and $_.incarnation -eq $Exchange.incarnation
    })
    if ($matches.Count -ne 1 -or $replies.Count -ne 1 -or $Exchange.outcome -cne 'reply' -or
        $Exchange.workerPid -ne $WorkerEnd.pid -or $Exchange.incarnation -ne $WorkerEnd.incarnation -or
        [string]$Exchange.returnedRequestId -cne $matches[0].requestId -or $Exchange.returnedIncarnation -ne $WorkerEnd.incarnation -or
        $matches[0].requestTick -ne $Exchange.requestTick -or $replies[0].tick -ne $Exchange.tick -or
        $replies[0].sequence -le $Exchange.sequence) { throw 'AddonDenial original request and reply differ' }
    $worker = $matches[0]
    $values = Read-ObservedWorkerReplyValues $worker ([string]$WorkerEnd.pid)
    $reply = Read-ObservedValidatedWorkerReply $replies[0] 'authority'
    if (!$values -or $values.contactAck -ne [int]$reply.contactAck -or $values.direction -ne $reply.direction) {
        throw 'AddonDenial worker reply differs from the Host validation'
    }
    Assert-ObservationNumber $worker.requestXmm 'observed request X' ([int]::MinValue)
    Assert-ObservationNumber $worker.requestContact 'observed request contact'
    if ($worker.requestXmm -gt [int]::MaxValue -or $worker.requestContact -gt 1) { throw 'Invalid AddonDenial request operands' }
    @{ Completion=$worker; Reply=$reply }
}

function Confirm-LiveAddonDenialEvidence($Launcher, $Receipt, $Plan, $PlanDigest, $Review, $Directory) {
    $original = $Review.OriginalPlan
    $startup = $Launcher.d29StartupBinding
    if ($Review.Subject -cne 'addon-read-denial' -or $Review.RunId -cne $Launcher.runId -or
        $Review.FullDisplayRunId -isnot [string] -or [string]::IsNullOrWhiteSpace($Review.FullDisplayRunId) -or
        $Review.FullDisplayRunId -ieq $Launcher.runId -or $Review.PlanSha256 -cne $PlanDigest -or
        $Review.LogSha256 -isnot [Collections.IDictionary] -or $original -isnot [hashtable] -or
        $original.ContainsKey('FullDisplay') -or $original.ContainsKey('D29Exercise') -or
        $original.AnchorTick -ne $Launcher.anchorTick -or $Launcher.mode -cne 'Full' -or $Receipt.mode -cne 'Full' -or
        $Launcher.scope -cne 'windows-live' -or $Launcher.subject -cne 'experiences/movement/multiplayer' -or
        $Receipt.subject -cne $Launcher.subject -or $Receipt.run -cne $Launcher.runId -or
        $Receipt.evidenceLayer -cne 'launcher-collection' -or $Receipt.result -cne 'pass' -or
        $null -eq $Receipt.exitCode -or $Receipt.exitCode -ne 0 -or $Plan.D29Exercise -isnot [string] -or
        $Plan.D29Exercise -cne 'AddonDenial' -or $Plan.Contains('FullDisplay') -or $Launcher.Contains('fullDisplayApplication') -or
        $Review.ReviewRef -isnot [string] -or [string]::IsNullOrWhiteSpace($Review.ReviewRef) -or
        $Review.ReviewRef -cne $startup.ReviewRef -or
        $startup.Case -cne 'AddonDenial' -or $startup.NativeCaseExpected -cne 'AddonDenial' -or
        $startup.ClaimsOnly -isnot [bool] -or !$startup.ClaimsOnly -or
        $startup.Run -ne $Launcher.sessionId -or $startup.Session -ne $Launcher.sessionId) {
        throw 'Missing independently reviewed original AddonDenial intake'
    }
    Assert-ObservationNumber $Launcher.anchorTick 'AddonDenial anchor' 1
    $anchor = $Launcher.anchorTick
    $projected = $original.Clone()
    $projected.D29Exercise = 'AddonDenial'
    if ((ConvertTo-LiveDisplayPlanCanonical $projected | ConvertTo-Json -Depth 32 -Compress) -cne
        (ConvertTo-LiveDisplayPlanCanonical $Plan | ConvertTo-Json -Depth 32 -Compress)) { throw 'AddonDenial annotation differs' }
    $steps = @($Plan.Steps | Where-Object Action -CEQ 'Control')
    $names = 'addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored',
        'expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control'
    $offsets = 1120,1200,1280,1360,1440,1520,1600,1680,1760,1840
    if ($Plan.Steps.Count -ne 46 -or ($steps.Control -join '|') -cne ($names -join '|') -or
        ($Plan.ProtectedControls -join '|') -cne ($names -join '|')) { throw 'Original AddonDenial operation inventory differs' }
    $ticks = @{}
    for ($i = 0; $i -lt $names.Count; $i++) {
        $name = $names[$i]
        if ($steps[$i].Role -cne 'Host' -or $steps[$i].Provider -cne 'Daybreak' -or
            $steps[$i].BeforeTick -ne $anchor + $offsets[$i]) { throw 'Original AddonDenial control fence differs' }
        $ticks[$name] = $Plan.Signals[$name].Tick
    }
    $roles = @{}
    foreach ($role in 'Host','A','B') {
        $record = Get-LiveViewerDisplayOne @($Launcher.processes | Where-Object role -CEQ $role) "AddonDenial $role"
        if ($record.attempt -ne 1 -or $record.stop -cne 'Clean' -or $null -eq $record.exit -or $record.exit -ne 0) {
            throw "Original AddonDenial $role is not closed"
        }
        $roles[$role] = $record
    }
    $hostRecord = $roles.Host
    if ($null -ne $startup.HostProcess -or $Review.HostProcess -isnot [long] -or $Review.HostProcess -ne $hostRecord.identity -or !$hostRecord.trace) { throw 'AddonDenial Host binding differs' }
    $pins = $Review.LogSha256
    $journal = @(Read-ObservationJson @(Read-LiveAddonDenialSource $Directory "$($hostRecord.trace).authority.jsonl" $pins))
    $header = $journal[0]; $footer = $journal[-1]
    if ($journal.Count -lt 3 -or $header.kind -cne 'authorityCapture' -or $header.schemaVersion -ne 1 -or
        $header.runId -ne $Launcher.sessionId -or $header.sessionId -ne $Launcher.sessionId -or $header.process -ne $hostRecord.identity -or
        $footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or $footer.incompleteTicks -ne 0 -or
        $footer.workerTelemetryDrops -ne 0) { throw 'Incomplete original AddonDenial authority journal' }
    $rows = @($journal[1..($journal.Count-2)])
    Assert-ObservationSequence $rows $footer.attempted $footer.written $footer.droppedRecords
    if (@($rows | Where-Object kind -CIn 'viewerDisplaySettings','viewerDisplayScheduled','viewerDisplay').Count) {
        throw 'AddonDenial cannot reuse per-player display evidence'
    }
    $lane = @{}; $exchanges = @{}; $publications = @{}
    foreach ($row in $rows) {
        switch -CaseSensitive ($row.kind) {
            laneCommit {
                if ($row.snapshotStatus -cne 'observed' -or $row.tick -ne $lane.Count + 1 -or !$row.snapshot) {
                    throw 'Missing consecutive AddonDenial commit'
                }
                $lane[[string]$row.tick] = $row
            }
            worker {
                $key = "$($row.incarnation)/$($row.requestId)"
                if ($exchanges.ContainsKey($key)) { throw 'Duplicate AddonDenial exchange' }
                $exchanges[$key] = $row
            }
            publishState {
                $key = "$($row.peer)/$($row.epoch)/$($row.tick)"
                if ($publications.ContainsKey($key)) { throw 'Duplicate AddonDenial publication' }
                $publications[$key] = $row.state
            }
        }
    }
    $beginTick = $anchor + 1361; $deadline = $anchor + 1376; $visibleTick = $anchor + 1469
    $begin = $lane[[string]$beginTick]; $restored = $lane[[string]$visibleTick]
    if ($begin.began -isnot [bool] -or !$begin.began -or !$restored -or
        $restored.snapshot.bodyId -ne $begin.snapshot.bodyId -or !$lane[[string]($anchor+1279)] -or
        $lane[[string]($anchor+1279)].snapshot.positionMm[0] -eq 0) { throw 'Missing physical AddonDenial onset or nonzero position' }
    Assert-ObservationNumber $begin.snapshot.bodyId 'AddonDenial onset body' 1
    $contactSamples = @(
        @{ Tick=$beginTick-1; Contacts=2 }
        @{ Tick=$beginTick; Contacts=3 }
        @{ Tick=$deadline; Contacts=3 }
        @{ Tick=$visibleTick; Contacts=3 }
    )
    foreach ($expected in $contactSamples) {
        $snapshot = $lane[[string]$expected.Tick].snapshot
        Assert-ObservationNumber $snapshot.bodyId 'AddonDenial checkpoint body' 1
        Assert-ObservationNumber $snapshot.contacts 'AddonDenial observed contact count'
        if ($snapshot.bodyId -ne $begin.snapshot.bodyId -or $snapshot.contacts -ne $expected.Contacts) {
            throw "AddonDenial third contact or retained count differs at tick $($expected.Tick)"
        }
    }
    $workerLog = $Review.WorkerLog
    $workerRecords = @(Read-ObservationJson @(Read-LiveAddonDenialSource $Directory $workerLog $pins))
    if (!$workerRecords.Count) { throw 'Missing original worker observations' }
    $last = $workerRecords[-1]
    $end = $last
    $child = Get-LiveViewerDisplayOne @($Launcher.workers | Where-Object pid -EQ $last.pid) 'AddonDenial worker'
    $ready = Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'workerReady' -and $_.incarnation -eq $last.incarnation }) 'AddonDenial worker start'
    if ($last.schemaVersion -ne 1 -or $child.hostPid -ne $hostRecord.pid -or $ready.workerPid -ne $last.pid -or
        ($workerLog -cne 'worker.log' -and $workerLog -cne "worker.log.incarnation-$($last.incarnation)")) {
        throw 'Foreign original AddonDenial worker stream'
    }
    if ($last.kind -ceq 'worker_footer') {
        if ($workerRecords.Count -lt 2 -or $last.complete -isnot [bool] -or !$last.complete -or
            $null -eq $child.exit -or $child.exit -ne 0) { throw 'Incomplete original AddonDenial worker footer' }
        $workerRows = @($workerRecords[0..($workerRecords.Count-2)])
        Assert-ObservationSequence $workerRows $last.attemptedRecords $last.writtenRecords $last.droppedRecords
    } else {
        # A killed worker supplies a pinned pre-interruption prefix, never a clean footer.
        $interruption = $Launcher.workerInterruption
        foreach ($field in 'controlTick','process','pid','requestId','requestTick','incarnation','qualificationSequence',
            'exchangeSequence','lostSequence','replacementSequence','replacementIncarnation','replacementProcess',
            'replacementShutdownSequence','recoveredExchangeSequence') {
            Assert-ObservationNumber $interruption[$field] "AddonDenial interruption $field" 1
        }
        $qualification = Get-LiveViewerDisplayOne @($rows | Where-Object kind -CEQ 'workerQualification') 'original AddonDenial qualification'
        foreach ($field in 'tick','requestId','workerPid','requestedIncarnation','incarnation') {
            Assert-ObservationNumber $qualification[$field] "AddonDenial qualification $field" 1
        }
        $loss = Get-LiveViewerDisplayOne @($rows | Where-Object { $_.kind -ceq 'workerLost' -and $_.incarnation -eq $last.incarnation }) 'original worker loss'
        $exitExchange = $exchanges["$($interruption.incarnation)/$($interruption.requestId)"]
        $control = Get-LiveViewerDisplayOne @($Launcher.controls | Where-Object name -CEQ 'worker-interrupted') 'original interruption receipt'
        $recover = Get-LiveViewerDisplayOne @($Launcher.controls | Where-Object name -CEQ 'fresh-worker-control') 'original recovery receipt'
        if ($child.stop -cne 'deliberate-interruption' -or ($child.exit -isnot [int] -and $child.exit -isnot [long]) -or
            $child.exit -eq 0 -or $interruption.hostProcess -ne $hostRecord.identity -or
            $interruption.authorityLog -cne "$($hostRecord.trace).authority.jsonl" -or
            $interruption.process -ne $child.identity -or $interruption.pid -ne $last.pid -or
            $interruption.incarnation -ne $last.incarnation -or $control.tick -ne $interruption.controlTick -or
            $control.evidenceId -cne $interruption.evidenceId -or $control.workerIncarnation -ne $last.incarnation -or
            $recover.workerIncarnation -ne $interruption.replacementIncarnation -or
            $qualification.sequence -ne $interruption.qualificationSequence -or $qualification.outcome -cne 'exited' -or
            $null -ne $qualification.refusal -or $null -ne $qualification.failure -or $null -ne $qualification.osErrorKind -or
            $qualification.workerPid -ne $last.pid -or $qualification.incarnation -ne $last.incarnation -or
            $qualification.requestedIncarnation -ne $last.incarnation -or $qualification.requestId -ne $interruption.requestId -or
            $qualification.tick -ne $interruption.requestTick -or $qualification.tick -lt $interruption.controlTick -or
            ($null -ne $qualification.exitCode -and $qualification.exitCode -ne $child.exit) -or
            $qualification.sequence -le $ready.sequence -or $loss.sequence -le $ready.sequence -or
            @($rows | Where-Object { $_.kind -ceq 'workerShutdown' -and $_.incarnation -eq $last.incarnation }).Count -or
            $loss.workerPid -ne $last.pid -or $loss.sequence -ne $interruption.lostSequence -or $loss.failure.kind -cne 'exited' -or
            ($null -ne $loss.failure.exitCode -and $loss.failure.exitCode -ne $child.exit)) {
            throw 'Missing actual AddonDenial interrupted-worker qualification and loss'
        }
        $nonReply = $exitExchange -and ($exitExchange.outcome -cin 'expired','unavailable' -or
            ($exitExchange.outcome -ceq 'fault' -and $exitExchange.failure.kind -ceq 'exited' -and
             ($null -eq $exitExchange.failure.exitCode -or $exitExchange.failure.exitCode -eq $child.exit)))
        $unchanged = $lane[[string]$qualification.tick]
        if (!$nonReply -or $exitExchange.sequence -ne $interruption.exchangeSequence -or $exitExchange.sequence -le $ready.sequence -or
            $exitExchange.workerPid -ne $last.pid -or $exitExchange.requestTick -ne $qualification.tick -or
            $exitExchange.tick -ne $qualification.tick -or $null -ne $exitExchange.returnedRequestId -or
            $null -ne $exitExchange.returnedIncarnation -or $exitExchange.tick -le $visibleTick -or
            $exitExchange.tick -gt $ticks['worker-interrupted'] -or !$unchanged -or
            $null -eq $unchanged.beforeXMm -or $null -eq $unchanged.afterXMm -or $unchanged.beforeXMm -ne $unchanged.afterXMm -or
            @($rows | Where-Object {
                $_.kind -ceq 'validatedWorkerReply' -and $_.incarnation -eq $last.incarnation -and $_.requestId -eq $qualification.requestId
            }).Count) {
            throw 'AddonDenial interruption returned a reply, changed the lane or lacks the original exchange'
        }
        $workerRows = $workerRecords
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        for ($i = 0; $i -lt $workerRows.Count; $i++) {
            $sample = $workerRows[$i]
            Assert-ObservationId $sample.requestId 'AddonDenial prefix request ID'
            Assert-ObservationNumber $sample.requestTick 'AddonDenial prefix request tick' 1
            $event = $exchanges["$($last.incarnation)/$($sample.requestId)"]
            if ($sample.sequence -ne $i+1 -or !$seen.Add($sample.requestId) -or !$event -or
                $event.workerPid -ne $last.pid -or $event.requestTick -ne $sample.requestTick -or
                $event.tick -ge $qualification.tick -or $event.sequence -le $ready.sequence -or $event.sequence -ge $loss.sequence) {
                throw 'Invalid interrupted AddonDenial worker prefix'
            }
            if (!(Test-ObservedWorkerCommit $event $sample $lane)) {
                $commit = $lane[[string]$event.tick]
                $sameReply = $sample.outcome -ceq 'reply' -and $event.outcome -ceq 'reply' -and
                    [string]$event.returnedRequestId -ceq $sample.requestId -and $event.returnedIncarnation -eq $last.incarnation
                $sameFault = $sample.outcome -cin 'module','trap','fuel','deadline','refused','internal' -and $event.outcome -ceq 'fault'
                if ((!$sameReply -and !$sameFault) -or !$commit -or $null -eq $commit.beforeXMm -or
                    $null -eq $commit.afterXMm -or $commit.beforeXMm -ne $commit.afterXMm) {
                    throw 'Unproven AddonDenial prefix commit'
                }
            }
        }
        if (@($exchanges.Values | Where-Object {
            $_.incarnation -eq $last.incarnation -and $_.sequence -gt $ready.sequence -and $_.tick -lt $qualification.tick -and
            $_.outcome -cin 'reply','fault' -and !$seen.Contains([string]$_.requestId)
        }).Count) { throw 'Missing completion in the AddonDenial interrupted prefix' }

        $replacement = Get-LiveViewerDisplayOne @($Launcher.workers | Where-Object identity -EQ $interruption.replacementProcess) 'AddonDenial replacement child'
        $replacementReady = Get-LiveViewerDisplayOne @($rows | Where-Object {
            $_.kind -ceq 'workerReady' -and $_.incarnation -eq $interruption.replacementIncarnation
        }) 'AddonDenial replacement ready'
        $replacementStop = Get-LiveViewerDisplayOne @($rows | Where-Object {
            $_.kind -ceq 'workerShutdown' -and $_.incarnation -eq $interruption.replacementIncarnation
        }) 'AddonDenial replacement shutdown'
        $recovered = Get-LiveViewerDisplayOne @($exchanges.Values | Where-Object sequence -EQ $interruption.recoveredExchangeSequence) 'AddonDenial recovered exchange'
        if ($interruption.replacementIncarnation -le $last.incarnation -or $replacement.pid -eq $last.pid -or
            $replacement.hostPid -ne $hostRecord.pid -or $null -eq $replacement.exit -or $replacement.exit -ne 0 -or
            $replacementReady.sequence -ne $interruption.replacementSequence -or $replacementReady.sequence -le $loss.sequence -or
            $replacementReady.workerPid -ne $replacement.pid -or $replacementStop.workerPid -ne $replacement.pid -or
            $replacementStop.sequence -ne $interruption.replacementShutdownSequence -or
            $replacementStop.clean -isnot [bool] -or !$replacementStop.clean -or
            $replacementStop.sequence -le $recovered.sequence -or $recovered.sequence -le $replacementReady.sequence -or
            $recovered.tick -le $ticks['worker-interrupted'] -or $recovered.tick -gt $ticks['fresh-worker-control']) {
            throw 'AddonDenial worker replacement lifecycle differs'
        }
        $replacementLog = "worker.log.incarnation-$($interruption.replacementIncarnation)"
        $freshRecords = @(Read-ObservationJson @(Read-LiveAddonDenialSource $Directory $replacementLog $pins))
        $freshEnd = $freshRecords[-1]
        if ($freshRecords.Count -lt 2 -or $freshEnd.kind -cne 'worker_footer' -or $freshEnd.schemaVersion -ne 1 -or
            $freshEnd.complete -isnot [bool] -or !$freshEnd.complete -or $freshEnd.pid -ne $replacement.pid -or
            $freshEnd.incarnation -ne $interruption.replacementIncarnation) { throw 'Incomplete AddonDenial replacement worker stream' }
        $freshRows = @($freshRecords[0..($freshRecords.Count-2)])
        Assert-ObservationSequence $freshRows $freshEnd.attemptedRecords $freshEnd.writtenRecords $freshEnd.droppedRecords
        $freshSample = Get-LiveViewerDisplayOne @($freshRows | Where-Object requestId -CEQ ([string]$recovered.requestId)) 'AddonDenial replacement completion'
        if ($freshSample.kind -cne 'worker_completion' -or $freshSample.schemaVersion -ne 1 -or
            $freshSample.pid -ne $replacement.pid -or $freshSample.incarnation -ne $freshEnd.incarnation -or
            $recovered.workerPid -ne $replacement.pid -or $recovered.incarnation -ne $freshEnd.incarnation -or
            $freshSample.requestTick -ne $recovered.requestTick -or !(Test-ObservedWorkerCommit $recovered $freshSample $lane)) {
            throw 'Missing actual committed AddonDenial worker recovery'
        }
    }
    if (@($workerRows | Where-Object {
        $_.kind -cne 'worker_completion' -or $_.schemaVersion -ne 1 -or $_.pid -ne $end.pid -or $_.incarnation -ne $end.incarnation
    }).Count) { throw 'Foreign AddonDenial worker row' }
    $deniedReplies = [Collections.Generic.List[object]]::new()
    $denials = @($exchanges.Values | Where-Object { $_.sequence -gt $begin.sequence -and $_.requestTick -ge $beginTick -and $_.requestTick -le $deadline })
    if (!$denials.Count) { throw 'Missing original denied contact exchange' }
    foreach ($event in $denials) {
        $proof = Join-LiveAddonDenialReply $event $rows $workerRows $end
        if ($event.sequence -le $begin.sequence -or $event.sequence -le $ready.sequence -or $event.tick -gt $deadline -or
            $proof.Completion.requestContact -ne 0 -or $proof.Reply.contactAck -or $null -ne $proof.Reply.contact) {
            throw 'Denied contact reached the guest or produced an acknowledgement'
        }
        $deniedReplies.Add(@{ HostExchangeSequence=$event.sequence; WorkerSequence=$proof.Completion.sequence; ValidationSequence=$proof.Reply.sourceSequence })
    }
    foreach ($tick in ($anchor+1280),($anchor+1440)) {
        $event = Get-LiveViewerDisplayOne @($exchanges.Values | Where-Object requestTick -EQ $tick) "AddonDenial position exchange $tick"
        $proof = Join-LiveAddonDenialReply $event $rows $workerRows $end
        $x = if ($tick -eq $anchor+1280) { 0 } else { $lane[[string]($tick-1)].snapshot.positionMm[0] }
        if ($event.sequence -le $ready.sequence -or $proof.Completion.requestXmm -ne $x -or ($tick -eq $anchor+1440 -and !$x)) {
            throw 'Missing actual masked or restored guest position'
        }
    }
    if (@($rows | Where-Object {
        ($_.kind -cin 'committedCue','publishCue' -and $_.tick -ge $beginTick -and $_.tick -le $visibleTick) -or
        ($_.kind -ceq 'validatedWorkerReply' -and $_.contact.beginTick -eq $beginTick)
    }).Count) {
        throw 'Authority emitted a denied or backfilled cue'
    }
    $clients = @{}
    $players = @{}
    foreach ($role in 'A','B') {
        $record = $roles[$role]
        $capture = @(Read-ObservationJson @(Read-LiveAddonDenialSource $Directory $record.trace $pins))
        $ch = $capture[0]; $ce = $capture[-1]
        if ($capture.Count -lt 3 -or $ch.kind -cne 'capture' -or $ch.role -cne 'client' -or $ch.schemaVersion -ne 1 -or
            $ch.process -ne $record.identity -or $ch.runId -ne $Launcher.sessionId -or $ch.sessionId -ne $Launcher.sessionId -or
            $ce.kind -cne 'end') { throw "Missing original AddonDenial $role capture" }
        Assert-ObservationSequence @($capture[1..($capture.Count-2)]) $ce.attempted $ce.written $ce.droppedRecords
        $client = Read-ObservationClient @(Read-LiveAddonDenialSource $Directory $record.log $pins)
        $binding = Get-LiveViewerDisplayOne @($rows | Where-Object {
            $_.kind -ceq 'admittedPeer' -and $_.epoch -eq $client.baseline.epoch -and (!$record.peer -or $_.peer -eq $record.peer) -and $null -ne $_.tick -and $_.tick -le $client.baseline.tick
        }) "original AddonDenial $role admission"
        Assert-ObservationNumber $binding.player "AddonDenial $role player" 1
        $players[$role] = $binding.player
        $snapshot = $client.snapshots[[string]$visibleTick]
        $publication = $publications["$($binding.peer)/$($binding.epoch)/$visibleTick"]
        if (!(Test-LiveNativeSnapshot $restored.snapshot $snapshot) -or !(Test-LiveNativeSnapshot $restored.snapshot $publication) -or
            @($client.cues | Where-Object { $_.tick -ge $beginTick -and $_.tick -le $visibleTick }).Count) {
            throw "AddonDenial $role lacks restored visibility or observed a denied cue"
        }
        $clients[$role] = $client
    }
    if ($clients.A.baseline.epoch -eq $clients.B.baseline.epoch -or $roles.A.identity -eq $roles.B.identity -or $players.A -eq $players.B) {
        throw 'AddonDenial original recipients overlap'
    }
    foreach ($expected in $contactSamples) {
        $owner = $lane[[string]$expected.Tick].snapshot.owner
        Assert-ObservationNumber $owner 'AddonDenial contact checkpoint owner' 1
        if ($owner -ne $players.B) { throw "AddonDenial contact checkpoint belongs to the wrong player at tick $($expected.Tick)" }
    }
    $stderr = @(Read-LiveAddonDenialSource $Directory $hostRecord.stderr $pins)
    $controls = @(Join-LiveNativeControlObservation $Launcher $Plan $hostRecord @{Samples=@()} $ticks $lane $clients @{} $publications @() $exchanges $stderr)
    if ($controls[4].armedTick -le $deadline -or $controls[4].armedTick -ge $anchor + 1440) {
        throw 'Original AddonDenial restoration is outside its fence'
    }
    [ordered]@{
        Scope='addon-read-denial'
        Status='observed-denial-and-restoration'
        RunId=$Launcher.runId
        BeginTick=$beginTick
        ReplyDeadline=$deadline
        RestoredVisibilityTick=$visibleTick
        ControlReceipts=$controls
        DeniedReplies=$deniedReplies.ToArray()
        OtherAdverseVerdicts='require-independent-review'
    }
}
