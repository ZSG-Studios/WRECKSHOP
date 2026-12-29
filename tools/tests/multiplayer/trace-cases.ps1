#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../live/trace.ps1"

function New-TraceFixture([switch] $Interrupt) {
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
        . "$PSScriptRoot/fixture-slot.ps1"
        $logs = Get-FixtureScratch 'test-live-fixtures' 'trace'
    } else {
        $logs = Join-Path (Get-Location).Path ".data/team/Execution/S1/EV9/$([guid]::NewGuid().ToString('N'))"
    }
    $null = New-Item -ItemType Directory -Path $logs
    $processes = @(
        @{role='Host';attempt=1;identity=101;pid=201;trace='host.trace.jsonl';log='host.log';stop='Clean';exit=0},
        @{role='A';attempt=1;identity=102;pid=202;trace='a.trace.jsonl';log='a.log';stop='Clean';exit=0},
        @{role='B';attempt=1;identity=103;pid=203;trace='b.trace.jsonl';log='b.log';stop='Clean';exit=0},
        @{role='BClean';attempt=2;identity=104;pid=204;trace='b2.trace.jsonl';log='b2.log';stop='Crash';exit=1},
        @{role='BCrash';attempt=3;identity=105;pid=205;trace='b3.trace.jsonl';log='b3.log';stop='Clean';exit=0}
    )
    foreach ($record in $processes) { $record.startedAt = '2026-01-01T00:00:00Z' }
    $offsets = @(1,2,3,4)
    $epochs = @(11,21,22,23)
    foreach ($record in $processes) {
        $role = if ($record.role -ceq 'Host') {'authority'} else {'client'}
        $header = @{kind='capture';schemaVersion=1;runId=77;sessionId=77;process=$record.identity;role=$role}
        $header | ConvertTo-Json -Compress | Set-Content -LiteralPath (Join-Path $logs $record.trace)
    }
    $path = Join-Path $logs 'host.trace.jsonl'
    foreach ($tick in $offsets) {
        "{`"kind`":`"tick`",`"sequence`":$tick,`"tick`":$tick}" | Add-Content -LiteralPath $path
    }
    $hostRows = [Collections.Generic.List[object]]::new()
    for ($i=0; $i -lt $epochs.Count; $i++) {
        $player = if (!$i) {301} else {302}
        $hostRows.Add(@{kind='admittedPeer';peer=401+$i;epoch=$epochs[$i];player=$player})
    }
    foreach ($tick in $offsets) {
        $x = if ($Interrupt -and $tick -eq 3) {20} else {$tick*10}
        $snapshot = @{bodyId=9;positionMm=@($x,0,0);owner=301;revision=$tick;contacts=1}
        $request = switch ($tick) {2 {17}; 3 {if ($Interrupt) {18}}; 4 {19}}
        $before = if ($Interrupt -and $tick -eq 3) {$x} else {$x-10}
        $hostRows.Add(@{kind='laneCommit';tick=$tick;snapshotStatus='observed';snapshot=$snapshot
            requestId=$request;beforeXMm=$before;afterXMm=$x})
        $hostRows.Add(@{kind='publishState';tick=$tick;peer=401;epoch=11;state=$snapshot})
        if ($tick -gt 1) {
            $hostRows.Add(@{kind='publishState';tick=$tick;peer=400+$tick;epoch=$epochs[$tick-1];state=$snapshot})
        }
    }
    $hostRows.Add(@{kind='committedCue';tick=2;id=201})
    $hostRows.Add(@{kind='workerReady';incarnation=1;workerPid=211;startupNs=100})
    $hostRows.Add(@{kind='worker';tick=2;requestTick=1;requestId=17;incarnation=1;workerPid=211;outcome='reply'
        returnedRequestId=17;returnedIncarnation=1})
    if ($Interrupt) {
        $hostRows.Add(@{kind='workerLost';incarnation=1;workerPid=211;failure=@{kind='exited';exitCode=9}})
        $hostRows.Add(@{kind='worker';tick=3;requestTick=3;requestId=18;incarnation=1;workerPid=211;outcome='unavailable'})
        $hostRows.Add(@{kind='workerQualification';tick=3;requestId=18;requestedIncarnation=1;incarnation=1
            workerPid=211;outcome='exited';exitCode=$null;refusal=$null;failure=$null;osErrorKind=$null})
    } else { $hostRows.Add(@{kind='workerShutdown';incarnation=1;workerPid=211;clean=$true}) }
    $hostRows.Add(@{kind='workerReady';incarnation=3;workerPid=213;startupNs=100;recoveryNs=1000})
    if ($Interrupt) {
        $hostRows.Add(@{kind='worker';tick=4;requestTick=4;requestId=20;incarnation=3;workerPid=213;outcome='unavailable'})
    }
    $hostRows.Add(@{kind='worker';tick=4;requestTick=3;requestId=19;incarnation=3;workerPid=213;outcome='reply'
        returnedRequestId=19;returnedIncarnation=3})
    $hostRows.Add(@{kind='workerShutdown';incarnation=3;workerPid=213;clean=$true})
    $hostRows.Add(@{kind='hostStop';tick=4;debt=0;appExitCode=0;sessionClosed=$true;endpointStopped=$true
        workerAtAppExit=$true;workerShutdown=$true})
    for ($i=0; $i -lt $hostRows.Count; $i++) { $hostRows[$i].sequence=$i+1 }
    $authority = @(@{kind='authorityCapture';schemaVersion=1;runId=77;sessionId=77;process=101}) + $hostRows.ToArray() +
        @(@{kind='end';attempted=$hostRows.Count;written=$hostRows.Count;droppedRecords=0;incompleteTicks=0;workerTelemetryDrops=0;lastTick=4;stopComplete=$true;complete=$true})
    $authority | ForEach-Object { $_ | ConvertTo-Json -Depth 6 -Compress } |
        Set-Content -LiteralPath (Join-Path $logs 'host.trace.jsonl.authority.jsonl')

    $aLines = @(
        'client_observation local_us=1 epoch=11 tick=1 body_id=9 position_mm=[10, 0, 0] owner=Some(301) revision=1 contacts=1 baseline=true'
        'client_observation local_us=2 epoch=11 tick=2 body_id=9 position_mm=[20, 0, 0] owner=Some(301) revision=2 contacts=1 baseline=false'
        'client_cue local_us=3 epoch=11 tick=2 id=201'
        'client_observation local_us=4 epoch=11 tick=3 body_id=9 position_mm=[30, 0, 0] owner=Some(301) revision=3 contacts=1 baseline=false'
        'client_observation local_us=5 epoch=11 tick=4 body_id=9 position_mm=[40, 0, 0] owner=Some(301) revision=4 contacts=1 baseline=false'
        'client_view phase=movement local_us=6 epoch=11 tick=1 body_id=9'
    )
    if ($Interrupt) { $aLines[3]=$aLines[3].Replace('[30, 0, 0]','[20, 0, 0]') }
    $aLines | Set-Content -LiteralPath (Join-Path $logs 'a.log')
    foreach ($tick in 2..4) {
        $record = $processes[$tick]
        $x = if ($Interrupt -and $tick -eq 3) {20} else {$tick*10}
        @(
            "client_observation local_us=1 epoch=$($epochs[$tick-1]) tick=$tick body_id=9 position_mm=[$x, 0, 0] owner=Some(301) revision=$tick contacts=1 baseline=true"
            "client_view phase=movement local_us=2 epoch=$($epochs[$tick-1]) tick=$tick body_id=9"
        ) | Set-Content -LiteralPath (Join-Path $logs $record.log)
    }
    foreach ($incarnation in 1,3) {
        $pidValue = 210 + $incarnation
        $name = if ($incarnation -eq 1) { 'worker.log' } else { 'worker.log.incarnation-3' }
        @(
            @{kind='worker_completion';schemaVersion=1;incarnation=$incarnation;pid=$pidValue;sequence=1
              requestId=[string](16+$incarnation);requestTick=$incarnation;outcome='reply'}
            @{kind='worker_footer';schemaVersion=1;incarnation=$incarnation;pid=$pidValue
              attemptedRecords=1;writtenRecords=1;droppedRecords=0;complete=$true}
        ) | Where-Object { !$Interrupt -or $incarnation -ne 1 -or $_.kind -ne 'worker_footer' } |
            ForEach-Object { $_ | ConvertTo-Json -Compress } | Set-Content -LiteralPath (Join-Path $logs $name)
    }
    $fixture = @{
        LogDirectory=$logs
        Launcher=@{
            schemaVersion=1;scope='windows-live';subject='experiences/movement/multiplayer';runId='capture-1';sessionId=77
            anchorTick=1;processes=$processes
            workers=@(
                @{role='Worker';hostPid=201;pid=211;identity=111;startedAt='2026-01-01T00:00:01Z';exit=0;log='worker.log'}
                @{role='Worker';hostPid=201;pid=213;identity=113;startedAt='2026-01-01T00:00:02Z';exit=0;log='worker.log'}
            )
            phases=@(
                @{signal='initial';role='A';attempt=1;process=102;log='a.log';line=1;tick=1;epoch=11}
                @{signal='joined';role='Host';attempt=1;process=101;log='host.trace.jsonl';line=3;tick=2}
                @{signal='clean';role='BClean';attempt=2;process=104;log='b2.log';line=1;tick=3;epoch=22}
                @{signal='crash';role='BCrash';attempt=3;process=105;log='b3.log';line=1;tick=4;epoch=23}
            )
        }
        Receipt=@{ subject='experiences/movement/multiplayer';run='capture-1';evidenceLayer='launcher-collection';launcher='launcher.json';result='pass';exitCode=0 }
        Plan=@{AnchorTick=1;Signals=@{
            initial=@{Kind='FirstBaseline';SourceRole='A';ByTick=1;Attempt=1}
            joined=@{Kind='ConfirmedTick';SourceRole='Host';Tick=2}
            clean=@{Kind='FirstBaseline';SourceRole='BClean';ByTick=3;Attempt=2}
            crash=@{Kind='FirstBaseline';SourceRole='BCrash';ByTick=4;Attempt=3}
        }}
        Expected=@{SchemaVersion=1;Scope='windows-live';Samples=@(
            @{Id='initial';To=@('A:1')}
            @{Id='joined';To=@('A:1','B:1')}
            @{Id='clean';To=@('A:1','B:2')}
            @{Id='crash';To=@('A:1','B:3')}
        )}
    }
    if ($Interrupt) {
        $fixture.Launcher.workers[0].exit = 9
        $fixture.Launcher.workers[0].stop = 'deliberate-interruption'
        $fixture.Launcher.controls = @(@{name='worker-interrupted';tick=3;evidenceId='stop-observed'})
        $fixture.Launcher.workerInterruption = @{
            hostProcess=101;process=111;pid=211;controlTick=3;evidenceId='stop-observed';incarnation=1
            authorityLog='host.trace.jsonl.authority.jsonl';requestId=18;requestTick=3
            qualificationSequence=($hostRows | Where-Object kind -CEQ 'workerQualification').sequence
            exchangeSequence=($hostRows | Where-Object requestId -EQ 18 | Where-Object kind -CEQ 'worker').sequence
            lostSequence=($hostRows | Where-Object kind -CEQ 'workerLost').sequence
            replacementSequence=($hostRows | Where-Object {$_.kind -ceq 'workerReady' -and $_.incarnation -eq 3}).sequence
            replacementIncarnation=3;replacementProcess=113
            replacementShutdownSequence=($hostRows | Where-Object kind -CEQ 'workerShutdown').sequence
            recoveredExchangeSequence=($hostRows | Where-Object kind -CEQ 'worker' | Where-Object requestId -EQ 19).sequence
        }
        $fixture.InterruptionReceipt = @{
            schemaVersion=1;kind='worker-interrupted';runId='capture-1';sessionId=77;authorityProcess=101
            workerPid=211;incarnation=1;requestId=18;tick=3;exitCode=9;evidenceId='stop-observed'
        }
        foreach ($match in @(@('clean','worker-interrupted'),@('crash','fresh-worker-control'))) {
            $fixture.Plan.Signals[$match[1]]=$fixture.Plan.Signals[$match[0]]
            $fixture.Plan.Signals.Remove($match[0])
            ($fixture.Launcher.phases | Where-Object signal -CEQ $match[0]).signal=$match[1]
            ($fixture.Expected.Samples | Where-Object Id -CEQ $match[0]).Id=$match[1]
        }
    }
    $fixture
}

function Update-QualificationFixture($Fixture, [scriptblock] $Change) {
    $path = Join-Path $Fixture.LogDirectory 'host.trace.jsonl.authority.jsonl'
    $rows = @(Get-Content -LiteralPath $path | ForEach-Object { ConvertFrom-Json -InputObject $_ -AsHashtable })
    $body = @(& $Change $rows[1..($rows.Count-2)])
    for ($i=0; $i -lt $body.Count; $i++) { $body[$i].sequence=$i+1 }
    $rows[-1].written=$body.Count
    $rows[-1].attempted=$body.Count
    @($rows[0]) + $body + @($rows[-1]) | ForEach-Object { $_ | ConvertTo-Json -Depth 8 -Compress } |
        Set-Content -LiteralPath $path
}

$inputSet = New-TraceFixture
$result = ConvertFrom-LiveTrace @inputSet
if ($result.authority.Count -ne 4 -or $result.recipients.Count -ne 7 -or $result.worker.Count -ne 2 -or
    $result.worker[1].incarnation -ne 3 -or $result.worker[1].hostTick -ne 4 -or $result.worker[1].process -cne '113' -or
    $result.recipients[5].process -cne '104' -or $result.recipients[5].epoch -ne 2 -or
    $result.recipients[6].process -cne '105' -or $result.recipients[6].epoch -ne 3 -or
    $result.recipients[1].cueIds[0] -cne '201' -or $result.recipients[4].cueIds.Count -ne 0) {
    throw 'Fixture failed: disconnect-and-sparse-worker-restart'
}
$inputSet = New-TraceFixture
$path = Join-Path $inputSet.LogDirectory 'b2.log'
(Get-Content -Raw -LiteralPath $path).Replace('[30, 0, 0]','[-7, 0, 0]') | Set-Content -NoNewline -LiteralPath $path
$result = ConvertFrom-LiveTrace @inputSet
if ($result.recipients[5].positionMm[0] -ne -7 -or $result.authority[2].positionMm[0] -ne 30) {
    throw 'Fixture failed: independent-disagreement-preserved'
}

$inputSet = New-TraceFixture
'client_cue local_us=4 epoch=22 tick=2 id=201' | Add-Content -LiteralPath (Join-Path $inputSet.LogDirectory 'b2.log')
$result = ConvertFrom-LiveTrace @inputSet
if ($result.recipients[5].cueIds.Count -ne 1 -or $result.recipients[5].cueIds[0] -cne '201') {
    throw 'Fixture failed: baseline-replay-remains-visible'
}

$inputSet = New-TraceFixture -Interrupt
$result = ConvertFrom-LiveTrace @inputSet
if ($result.worker.Count -ne 1 -or $result.worker[0].incarnation -ne 3 -or
    $result.interruptedWorker.status -cne 'incomplete-prefix-only' -or $result.interruptedWorker.terminalRecordPresent -or
    $result.interruptedWorker.committedPrefix.Count -ne 1 -or
    $result.interruptedWorker.committedPrefix[0].requestId -cne '17' -or $result.interruptedWorker.restart.requestId -cne '19' -or
    $result.interruptedWorker.qualificationSequence -ne $inputSet.Launcher.workerInterruption.qualificationSequence -or
    $result.clientViews.Count -ne 4) {
    throw 'Fixture failed: bounded-interruption-prefix-and-fresh-commit'
}
$inputSet.Remove('InterruptionReceipt')
$inputSet.Plan.Steps = @(
    @{Action='Control';Control='worker-interrupted';BeforeTick=3}
    @{Action='Control';Control='fresh-worker-control';BeforeTick=4}
)
$digest = 'B' * 64
$inputSet.Launcher.controls = @(
    @{name='worker-interrupted';scope='armedOwnedWorkerLoss';role='Host';attempt=1;process=101;serverPid=201
        requestOrdinal=1;tick=2;notBeforeTick=2;beforeTick=3;workerIncarnation=1;nativeEvidenceId='host-control-201-1-2'
        receiptPath='connection-evidence/control-1.json';receiptSha256=$digest;evidenceId="connection-evidence/control-1.json@$digest"}
    @{name='fresh-worker-control';scope='recoveryReady';role='Host';attempt=1;process=101;serverPid=201
        requestOrdinal=2;tick=3;notBeforeTick=3;beforeTick=4;workerIncarnation=3;nativeEvidenceId='host-control-201-2-3'
        receiptPath='connection-evidence/control-2.json';receiptSha256=$digest;evidenceId="connection-evidence/control-2.json@$digest"}
)
$inputSet.Launcher.workerInterruption.controlTick = 2
$inputSet.Launcher.workerInterruption.evidenceId = $inputSet.Launcher.controls[0].evidenceId
$result = ConvertFrom-LiveTrace @inputSet
if ($result.interruptedWorker.terminalRecordPresent -or $result.interruptedWorker.restart.requestId -cne '19' -or
    $result.nativeControls.Count -ne 2 -or $result.nativeControls[0].scope -cne 'armedOwnedWorkerLoss') {
    throw 'Fixture failed: launcher-and-sidecar-without-legacy-receipt'
}

$cases = @(
    @{id='incomplete-collection';reason='completed launcher collection'; change={param($f) $f.Receipt.result='fail'}}
    @{id='wrong-client-attempt';reason='mismatched observed scenario checkpoint'; change={param($f) $f.Launcher.phases[2].process=103}}
    @{id='missing-worker-footer';reason='Missing complete worker footer'; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        $first = Get-Content -LiteralPath $p -TotalCount 1
        $first | Set-Content -LiteralPath $p
    }}
    @{id='wrong-worker-pid';reason='worker identity mismatch'; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        (Get-Content -Raw -LiteralPath $p).Replace('"pid":213','"pid":333') | Set-Content -NoNewline -LiteralPath $p
    }}
    @{id='wrong-worker-tick';reason='tick correlation mismatch'; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        (Get-Content -Raw -LiteralPath $p).Replace('"requestTick":3','"requestTick":2') | Set-Content -NoNewline -LiteralPath $p
    }}
    @{id='missing-launcher-interruption-receipt';reason='launcher worker interruption receipt'; interrupted=$true; change={
        param($f) $f.Launcher.Remove('workerInterruption')
    }}
    @{id='wrong-interrupted-child-exit';reason='loss or replacement lifecycle differs from sidecar'; interrupted=$true; change={
        param($f) $f.Launcher.workers[0].exit=8
    }}
    @{id='uncommitted-prefix';reason='Unproven pre-interruption committed prefix'; interrupted=$true; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log'
        (Get-Content -Raw -LiteralPath $p).Replace('"reply"','"trap"') | Set-Content -NoNewline -LiteralPath $p
    }}
    @{id='unproven-prefix-gap';reason='Worker completion producer identity mismatch'; interrupted=$true; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log'
        (Get-Content -Raw -LiteralPath $p).Replace('"sequence":1','"sequence":2') | Set-Content -NoNewline -LiteralPath $p
    }}
    @{id='missing-fresh-commit';reason='fresh post-restart commit'; interrupted=$true; change={
        param($f) $p=Join-Path $f.LogDirectory 'worker.log.incarnation-3'
        (Get-Content -Raw -LiteralPath $p).Replace('"reply"','"trap"') | Set-Content -NoNewline -LiteralPath $p
    }}
    @{id='missing-complete-host-stop';reason='Missing complete authority footer'; change={
        param($f) $p=Join-Path $f.LogDirectory 'host.trace.jsonl.authority.jsonl'
        (Get-Content -Raw -LiteralPath $p).Replace('"stopComplete":true','"stopComplete":false') | Set-Content -NoNewline -LiteralPath $p
    }}
    @{id='missing-view-observation';reason='Missing client movement view'; change={
        param($f) $p=Join-Path $f.LogDirectory 'b3.log'
        $line = Get-Content -LiteralPath $p -TotalCount 1
        $line | Set-Content -LiteralPath $p
    }}
    @{id='missing-peer-expiry';reason='Missing observed old-peer expiry'; change={
        param($f)
        $f.Plan.Signals.crash=@{Kind='ConfirmedTickAfterPeerExpiry';SourceRole='Host';Tick=4
            RequiresPeerExpiry=@{Player='B';Attempt=2;ProcessRole='BClean';TimeoutSeconds=10;BeforeTick=4}}
        $f.Launcher.phases[3]=@{signal='crash';role='Host';attempt=1;process=101;log='host.trace.jsonl';line=5;tick=4}
    }}
    @{id='missing-qualification-row';reason='Missing or unrelated worker qualification';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows) $rows | Where-Object kind -CNE 'workerQualification' }
    }}
    @{id='refused-already-exited';reason='does not confirm the selected owned exchange';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').outcome='refused'
            ($rows | Where-Object kind -CEQ 'workerQualification').refusal='alreadyExited'
            ($rows | Where-Object kind -CEQ 'workerQualification').exitCode=9
            $rows
        }
    }}
    @{id='qualification-wrong-requested-incarnation';reason='does not confirm the selected owned exchange';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').requestedIncarnation=3
            $rows
        }
    }}
    @{id='qualification-unrelated-tick';reason='does not confirm the selected owned exchange';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').tick=2
            $rows
        }
    }}
    @{id='qualification-wrong-exit';reason='matching actual child exit';interrupted=$true;change={
        param($f) Update-QualificationFixture $f { param($rows)
            ($rows | Where-Object kind -CEQ 'workerQualification').exitCode=11
            $rows
        }
    }}
    @{id='unrelated-qualification-in-normal-run';reason='Unrelated worker qualification observation';change={
        param($f) Update-QualificationFixture $f { param($rows)
            $rows[0..($rows.Count-2)]
            @{kind='workerQualification';tick=3;requestId=18;requestedIncarnation=1;incarnation=1;workerPid=211;outcome='exited'}
            $rows[-1]
        }
    }}
    @{id='launcher-recovery-cites-unrelated-row';reason='fresh post-restart commit';interrupted=$true;change={
        param($f)
        $f.Launcher.workerInterruption.recoveredExchangeSequence = [long]$f.Launcher.workerInterruption.replacementSequence + 1
    }}
)
foreach ($case in $cases) {
    $inputSet = New-TraceFixture -Interrupt:([bool]$case.interrupted)
    $null = & $case.change $inputSet
    $message = $null
    try { $null = ConvertFrom-LiveTrace @inputSet } catch { $message = $_.Exception.Message }
    if (!$message -or !$message.Contains($case.reason)) { throw "Fixture failed: $($case.id): $message" }
}
function New-NativeControlFixture {
    $names = 'grants-restored','expired-generation','bad-second-command','bad-worker-reply'
    $launcher = @{controls=@()}
    $plan = @{Steps=@()}
    $expected = @{Samples=@()}
    $ticks = @{}
    $lane = @{}
    $clients = @{ A=@{binding=@{peer=71;epoch=11};snapshots=@{};cues=@()} }
    $publications = @{}
    for ($tick = 2; $tick -le 8; $tick++) {
        $state = @{bodyId=9;positionMm=@(25,0,0);owner=301;revision=4;contacts=2}
        $lane[[string]$tick] = @{snapshot=$state;beforeXMm=25;afterXMm=25}
        $clients.A.snapshots[[string]$tick] = $state.Clone()
        $publications["71/11/$tick"] = $state.Clone()
    }
    for ($index = 0; $index -lt $names.Count; $index++) {
        $name = $names[$index]
        $ordinal = $index + 1
        $checkpoint = 2 * $ordinal
        $armed = $checkpoint - 1
        $path = "connection-evidence/control-$ordinal.json"
        $digest = 'A' * 64
        $scope = if ($index) { 'armedHostValidatorFixture' } else { 'nativeHostOperation' }
        $plan.Steps += @{Action='Control';Control=$name;BeforeTick=$checkpoint}
        $expected.Samples += @{Id=$name;To=@('A:1')}
        $ticks[$name] = $checkpoint
        $launcher.controls += @{
            name=$name;scope=$scope;role='Host';attempt=1;process=101;serverPid=201;workerIncarnation=3
            receiptPath=$path;receiptSha256=$digest;evidenceId="$path@$digest";nativeEvidenceId="host-control-201-$ordinal-$armed"
            tick=$armed;notBeforeTick=$armed;beforeTick=$checkpoint;requestOrdinal=$ordinal
        }
    }
    @{
        Launcher=$launcher;Plan=$plan;HostRecord=@{attempt=1;identity=101;pid=201};Expected=$expected;Ticks=$ticks
        Lane=$lane;Clients=$clients;Recipients=@{'A:1'='A'};Publications=$publications;HostCues=@()
        HostWorker=@{
            '3/18'=@{tick=5;sequence=30;outcome='reply';incarnation=3;returnedRequestId=18;returnedIncarnation=3}
            '3/19'=@{tick=7;sequence=35;outcome='reply';incarnation=3;returnedRequestId=19;returnedIncarnation=3}
        }
        Lines=@(
            'host_validator_fixture control=expired-generation tick=3 target=3 sequence=28 refusal=Some(Stale)'
            'host_validator_fixture control=bad-second-command tick=5 request=18 refusal=Reply unchanged=true'
            'host_validator_fixture control=bad-worker-reply tick=7 request=19 refusal=Reply unchanged=true'
        )
    }
}

$native = New-NativeControlFixture
$join = @(Join-LiveNativeControlObservation @native)
if ($join.Count -ne 4 -or $join[0].observations.Count -ne 0 -or $join[1].observations[0].inputSequence -ne 28 -or
    $join[2].observations[0].workerExchangeSequence -ne 30 -or $join[3].observations[0].requestId -ne 19 -or
    $native.HostWorker['3/19'].outcome -cne 'reply') {
    throw 'Native validator fixture receipts lost actual observations or changed the wire outcome'
}
$nativeCases = @(
    @{id='native-validator-arming-only';reason='Missing actual host validator fixture outcome';change={param($f) $f.Lines=@()}}
    @{id='native-control-receipt-scope';reason='Bound native control receipt differs';change={param($f) $f.Launcher.controls[1].scope='nativeHostOperation'}}
    @{id='native-control-receipt-host';reason='Bound native control receipt differs';change={param($f) $f.Launcher.controls[1].serverPid=202}}
    @{id='native-validator-unproven-result';reason='unconfirmed host validator fixture rejection';change={
        param($f) $f.Lines[2]=$f.Lines[2].Replace('unchanged=true','unchanged=false')
    }}
    @{id='native-validator-unrelated-request';reason='lacks its ordinary worker exchange counterpart';change={
        param($f) $f.Lines[2]=$f.Lines[2].Replace('request=19','request=99')
    }}
    @{id='native-validator-duplicate';reason='Duplicate or out-of-window';change={param($f) $f.Lines+=@($f.Lines[2])}}
    @{id='native-validator-authority-change';reason='Authority changed';change={param($f) $f.Lane['7'].snapshot.revision=5}}
    @{id='native-validator-recipient-change';reason='Recipient disagrees';change={param($f) $f.Clients.A.snapshots['8'].contacts=3}}
)
foreach ($case in $nativeCases) {
    $native = New-NativeControlFixture
    & $case.change $native
    $message = $null
    try { $null = Join-LiveNativeControlObservation @native } catch { $message = $_.Exception.Message }
    if (!$message -or !$message.Contains($case.reason)) { throw "Fixture failed: $($case.id): $message" }
}
function New-FullExpiryTraceFixture([scriptblock] $Change) {
    $fixture = New-TraceFixture
    $launcher = $fixture.Launcher
    $launcher.processes[3].crashObservedTick = 4
    $launcher.processes[3].stopDiagnostics = @{verdict='crash-exit'}

    $hostPath = Join-Path $fixture.LogDirectory 'host.trace.jsonl.authority.jsonl'
    $native = @(Read-ObservationJson @(Read-ObservationLog $fixture.LogDirectory 'host.trace.jsonl.authority.jsonl'))
    $fresh = $native | Where-Object epoch -EQ 23 | Where-Object kind -CEQ 'admittedPeer'
    $fresh.tick = 8
    $retired = @{kind='retiredPeer';peer=403;epoch=22;player=302;reason='timeout';tick=5
        timeoutSeconds=10;idleMilliseconds=10000;oldExpiryNs=$null}
    $rows = [Collections.Generic.List[object]]::new()
    foreach ($row in $native[1..($native.Count-2)]) {
        if ($row -eq $fresh) { continue }
        if ($row.tick -eq 4) {
            if ($row.kind -ceq 'laneCommit') {
                foreach ($tick in 4..7) {
                    $stationary = @{bodyId=9;positionMm=@(30,0,0);owner=301;revision=3;contacts=1}
                    $rows.Add(@{kind='laneCommit';tick=$tick;snapshotStatus='observed';snapshot=$stationary
                        requestId=$null;beforeXMm=30;afterXMm=30})
                    if ($tick -eq 5) { $rows.Add($retired) }
                    if ($tick -eq 7) { $rows.Add(@{kind='publishState';tick=7;peer=401;epoch=11;state=$stationary}) }
                }
                $rows.Add($fresh)
            }
            $row.tick = 8
        }
        $rows.Add($row)
    }

    $phase = @{signal='away';role='Host';attempt=1;process=101;log='host.trace.jsonl';line=6;tick=7
        peerRetirement=@{role='BClean';attempt=2;process=104;peer=403;epoch=22;player=302;tick=5
            timeoutSeconds=10;idleMilliseconds=10000;reason='timeout';crashObservedTick=4;admissionSequence=3;beforeTick=6;firstAdmissionSequence=2;firstEpoch=21}}
    $fixture.Plan.Signals.away = @{Kind='ConfirmedTickAfterPeerExpiry';SourceRole='Host';Tick=7
        RequiresPeerExpiry=@{Player='B';Attempt=2;ProcessRole='BClean';TimeoutSeconds=10;BeforeTick=6}}
    $fixture.Plan.Signals.crash.ByTick = 8
    $launcher.phases[3].tick = 8
    $launcher.phases += $phase
    $samples = $fixture.Expected.Samples
    $fixture.Expected.Samples = @($samples[0..2])+@(@{Id='away';To=@('A:1')})+@($samples[3])
    $fixture.PeerExpiryReceipt = @{schemaVersion=1;kind='peer-expired';reason='timeout';runId='capture-1'
        sessionId=77;authorityProcess=101;clientProcess=104;peer=403;epoch=22;timeoutSeconds=10;tick=5;evidenceId='fixture-timeout'}

    $phase.peerRetirement.sequence = $rows.IndexOf($retired)+1
    if ($Change) { $null = & $Change $retired $fresh $rows $fixture }
    for ($index=0; $index -lt $rows.Count; $index++) { $rows[$index].sequence = $index+1 }
    $footer = $native[-1]
    $footer.attempted = $rows.Count
    $footer.written = $rows.Count
    $footer.lastTick = 8
    (@($native[0])+$rows.ToArray()+@($footer)) | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 8 } |
        Set-Content -LiteralPath $hostPath
    foreach ($file in 'a.log','b3.log') {
        $path = Join-Path $fixture.LogDirectory $file
        $lines = @(Get-Content -LiteralPath $path)
        if ($file -ceq 'a.log') {
            $lines[4]='client_observation local_us=5 epoch=11 tick=7 body_id=9 position_mm=[30, 0, 0] owner=Some(301) revision=3 contacts=1 baseline=false'
            $lines += 'client_observation local_us=7 epoch=11 tick=8 body_id=9 position_mm=[40, 0, 0] owner=Some(301) revision=4 contacts=1 baseline=false'
        } else {
            $lines = @($lines | ForEach-Object { $_.Replace(' tick=4 ', ' tick=8 ') })
        }
        $lines | Set-Content -LiteralPath $path
    }
    '{"kind":"tick","sequence":5,"tick":7}' | Add-Content -LiteralPath (Join-Path $fixture.LogDirectory 'host.trace.jsonl')
    $fixture
}

$fullExpiry = New-FullExpiryTraceFixture
$verified = ConvertFrom-LiveTrace @fullExpiry
if ($verified.authority.Count -ne 5) { throw 'Full native timeout fixture lost a checkpoint' }
$expiryCases = @(
    @{id='full-timeout-canonical-kind-mislabeled';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Plan.Signals['b-crash-away']=@{Kind='ConfirmedTick';SourceRole='Host';Tick=7}
        $fixture.Plan.Signals.Remove('away')
        $fixture.Launcher.phases[-1].signal='b-crash-away'
        $fixture.Expected.Samples[3].Id='b-crash-away'
        $fixture.PeerExpiryReceipt=$null
        $rows.Remove($row)
    }}
    @{id='full-timeout-canonical-omitted';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Launcher.mode='Full'
        $fixture.Plan.Signals.Remove('away')
        $fixture.Launcher.phases=@($fixture.Launcher.phases[0..3])
        $fixture.Expected.Samples=@($fixture.Expected.Samples[0..2])+@($fixture.Expected.Samples[4])
    }}
    @{id='full-timeout-canonical-sample-duplicated';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Plan.Signals['b-crash-away']=$fixture.Plan.Signals.away
        $fixture.Plan.Signals.Remove('away')
        $fixture.Launcher.phases[-1].signal='b-crash-away'
        $fixture.Expected.Samples[3].Id='b-crash-away'
        $fixture.Expected.Samples+=@{Id='b-crash-away';To=@('A:1')}
    }}
    @{id='full-timeout-canonical-alias-duplicates-predicate';reason='canonical Full crash-away expiry';change={
        param($row,$fresh,$rows,$fixture)
        $fixture.Plan.Signals['b-crash-away']=$fixture.Plan.Signals.away
        $fixture.Launcher.phases[-1].signal='b-crash-away'
        $fixture.Expected.Samples[3].Id='b-crash-away'
    }}
    @{id='full-timeout-missing-native-retirement';reason='authoritative B:2 timeout';change={param($row,$fresh,$rows) $rows.Remove($row)}}
    @{id='full-timeout-missing-receipt';reason='Missing observed old-peer expiry';change={
        param($row,$fresh,$rows,$fixture) $fixture.PeerExpiryReceipt=$null
    }}
    @{id='full-timeout-at-exclusive-cutoff';reason='Missing observed old-peer expiry';change={
        param($row,$fresh,$rows,$fixture) $row.tick=6; $fixture.PeerExpiryReceipt.tick=6
    }}
    @{id='full-timeout-unknown-kind';reason='Unknown authority observation kind';change={param($row) $row.kind='unknownRetirement'}}
    @{id='full-timeout-unknown-cause';reason='authoritative B:2 timeout';change={param($row) $row.reason='unknown'}}
    @{id='full-timeout-missing-idle';reason='authoritative B:2 timeout';change={param($row) $row.Remove('idleMilliseconds')}}
    @{id='full-timeout-short-idle';reason='authoritative B:2 timeout';change={param($row) $row.idleMilliseconds=9999}}
    @{id='full-timeout-duplicate-retirement';reason='repeated or out-of-order native retirement';change={
        param($row,$fresh,$rows) $rows.Insert($rows.IndexOf($row)+1,$row.Clone())
    }}
    @{id='full-timeout-retired-before-admission';reason='repeated or out-of-order native retirement';change={
        param($row,$fresh,$rows) $rows.Remove($row); $rows.Insert(0,$row)
    }}
    @{id='full-timeout-replacement-before-retirement';reason='authoritative B:2 timeout';change={
        param($row,$fresh,$rows) $rows.Remove($fresh); $rows.Insert($rows.IndexOf($row),$fresh)
    }}
    @{id='full-timeout-receipt-disagrees';reason='authoritative B:2 timeout';change={param($row,$fresh,$rows,$fixture) $fixture.PeerExpiryReceipt.tick=4}}
    @{id='full-timeout-reversed-b-admissions';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows,$fixture)
        $first=$rows[1]; $rows[1]=$rows[2]; $rows[2]=$first
        $fixture.Launcher.phases[-1].peerRetirement.admissionSequence=2
        $fixture.Launcher.phases[-1].peerRetirement.firstAdmissionSequence=3
    }}
    @{id='full-timeout-a-admitted-after-b';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows,$fixture)
        $first=$rows[0]; $rows[0]=$rows[1]; $rows[1]=$first
        $fixture.Launcher.phases[-1].peerRetirement.firstAdmissionSequence=1
    }}
    @{id='full-timeout-late-prior-retirement';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows)
        $rows.Insert($rows.IndexOf($row),@{kind='retiredPeer';epoch=21;peer=402;player=302;tick=4
            reason='unknown';timeoutSeconds=10;idleMilliseconds=$null})
    }}
    @{id='full-timeout-wrong-first-admission-ordinal';reason='phase lacks the matched retirement';change={
        param($row,$fresh,$rows,$fixture) $fixture.Launcher.phases[-1].peerRetirement.firstAdmissionSequence=1
    }}
    @{id='full-timeout-wrong-launched-a-ordinal';reason='native admission or prior retirement order';change={
        param($row,$fresh,$rows,$fixture) $fixture.Launcher.processes[1].admissionSequence=2
    }}
    @{id='full-timeout-phase-disagrees';reason='phase disagrees with native retirement';change={
        param($row,$fresh,$rows,$fixture) $fixture.Launcher.phases[-1].peerRetirement.idleMilliseconds=10001
    }}
)
foreach ($case in $expiryCases) {
    $fixture = New-FullExpiryTraceFixture $case.change
    $message = try { $null = ConvertFrom-LiveTrace @fixture } catch { $_.Exception.Message }
    if (!$message -or !$message.Contains($case.reason)) { throw "Fixture failed: $($case.id): $message" }
}

[pscustomobject]@{
    Result='pass'
    Positive=@('disconnect-and-sparse-worker-restart','independent-disagreement-preserved','baseline-replay-remains-visible','bounded-interruption-prefix-and-fresh-commit','launcher-and-sidecar-without-legacy-receipt','native-validator-copies-and-unchanged-state','full-native-timeout-retirement')
    Negative=@($cases.id) + @($nativeCases.id) + @($expiryCases.id)
}
