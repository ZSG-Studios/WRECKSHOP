#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../trace-readback/reader.ps1"
. "$PSScriptRoot/occurrence-closure.ps1"

function New-RP35Fixture([string] $Leg) {
    $time = if ($Leg -ceq 'zero') { 1000 } else { 2000 }
    $a = @{ Run=71; Session=72; Process=83; Peer=91; Player=31; Epoch=4; Exit=0; Complete=$true; Dropped=0 }
    $b = @{ Run=71; Session=72; Process=84; Peer=92; Player=32; Epoch=5; Exit=0; Complete=$true; Dropped=0 }
    $aLines = [Collections.Generic.List[string]]::new()
    $bLines = [Collections.Generic.List[string]]::new()
    $aLines.Add("client_observation local_us=1 epoch=4 tick=$($time-788) body_id=7 position_mm=[-100, 0, 0] owner=None revision=0 contacts=0 baseline=true")
    $aLines.Add("client_input local_us=2 epoch=4 sequence=1 confirmed_tick=$($time-788) target_tick=$($time-782) action=take")
    $aLines.Add("client_outcome local_us=3 epoch=4 sequence=1 settled_through=1 tick=$($time-782) request_id=21 refusal=None")
    $rows = [Collections.Generic.List[object]]::new()
    $rows.Add(@{ kind='admittedPeer'; peer=91; epoch=4; player=31; tick=$time-800 })
    $rows.Add(@{ kind='admittedPeer'; peer=92; epoch=5; player=32; tick=$time-30 })
    $nativeRows = [Collections.Generic.List[long]]::new()
    $appOrder = 20
    $eligibility = @{}
    $sources = @{}
    for ($i=0; $i -lt 5; $i++) {
        $target = $time+12+$i
        $eligibility[[long]$target] = $target-16
        $key = @{kind='gameplayTrial';leg=$Leg;event=$i;action='right';peer=91;player=31;epoch=4
            inputSequence=$i+2;targetTick=$target;formationRef=$i+1;occurrenceRef=$i+11}
        $arrivalOrdinal = $i+1+[int]($i -gt 0)
        $rows.Add($key + @{eventKind='rawArrival';arrivalOrdinal=$arrivalOrdinal;arrivalTick=$time+$i
            provenance='observed';arrivalKind='original'})
        $source = $key + @{originalArrivalOrdinal=$arrivalOrdinal;sourceTick=$time+$i;availableTick=$time+$i}
        $sources[$i] = $source
        $rows.Add($source + @{eventKind='sourceSlot'})
        $rows.Add($source + @{eventKind='decision';decisionTick=$time+$i;dropped=($Leg -ceq 'impaired' -and $i -eq 2)})
        if ($i -eq 0) {
            # A genuine independent retry shares the formation but has its own occurrence.
            $retry = $key.Clone()
            $retry.occurrenceRef = 31
            $rows.Add($retry + @{eventKind='rawArrival';arrivalOrdinal=2;arrivalTick=$time+1
                provenance='observed';arrivalKind='retry'})
            $rows.Add($retry + @{eventKind='retryDisposition';arrivalOrdinal=2;originalArrivalOrdinal=1
                dispositionTick=$time+1;disposition='excluded-retry'})
        }
    }
    $releases = if ($Leg -ceq 'zero') { '0 0 0','1 1 0','2 2 0','3 3 0','4 4 0' } else {
        '5 1 0','5 3 0','6 1 1','7 0 0','8 0 1','13 4 0'
    }
    for ($i=0; $i -lt $releases.Count; $i++) {
        $offset,$eventId,$copy = $releases[$i].Split(' ')
        $tick=$time+[int]$offset
        $release=$sources[[int]$eventId]+@{releaseOrdinal=$i;copy=[int]$copy;plannedReleaseTick=$tick;actualReleaseTick=$tick}
        $rows.Add($release + @{eventKind='scheduledRelease'})
        $rows.Add($release + @{eventKind='queued';queueTick=$tick;lastCollectedTick=$tick-1})
        $nativeRows.Add($rows.Count+1)
        $rows.Add(@{kind='host_input_collected';peer=91;player=31;action='right';epoch=4;inputSequence=$release.inputSequence
            targetTick=$release.targetTick;collectedTick=$tick;collectOrdinal=$i+5})
        $stamp = $appOrder+$i
        $rows.Add($release + @{eventKind='collected';collectedTick=$tick;callbackRef=$rows.Count;provenance='observed'
            applicationTick=$tick;applicationOrder=$stamp;priorCallbackStatus=if ($i) {'observed'} else {'noneObserved'}
            priorCallbackApplicationOrder=if ($i) {$stamp-1} })
        $rows.Add($release + @{eventKind='queueDisposition';dispositionTick=$tick
            disposition=if ([int]$copy) {'coalesced'} else {'selected'} })
    }
    $cueOffset = if ($Leg -ceq 'zero') { 16 } else { 17 }
    $cueTick = $time+$cueOffset
    $direction = [int]($Leg -ceq 'zero')
    $positions = if ($Leg -ceq 'zero') { @(-90,-80,-70,-60,-50,-50) } else { @(-90,-80,-80,-70,-60,-60) }
    for ($i=0; $i -le 57; $i++) {
        $tick=$time+$i
        $contacts=[int]($i -ge $cueOffset-1)
        $x=if ($i -lt 12) {-100} else {$positions[[Math]::Min($i-12,5)]}
        $rows.Add(@{ kind='laneCommit';tick=$tick;snapshotStatus='observed';began=($i -eq $cueOffset-1)
            snapshot=@{bodyId=7;owner=31;positionMm=@($x,0,0);revision=1;contacts=$contacts} })
        $aLines.Add("client_observation local_us=$($i+3) epoch=4 tick=$tick body_id=7 position_mm=[$x, 0, 0] owner=Some(31) revision=1 contacts=$contacts baseline=false")
        $first=if ($i -eq 0) {'true'} else {'false'}
        $bLines.Add("client_observation local_us=$($i+3) epoch=5 tick=$tick body_id=7 position_mm=[$x, 0, 0] owner=Some(31) revision=1 contacts=$contacts baseline=$first")
        if ($i -lt 5) {
            $aLines.Add("client_input local_us=$($i+3) epoch=4 sequence=$($i+2) confirmed_tick=$tick target_tick=$($tick+12) action=right")
        }
        if ($tick -eq $cueTick) {
            $rows.Add(@{kind='worker';tick=$tick;requestTick=$tick;requestId=55;incarnation=6;workerPid=302;outcome='reply';returnedRequestId=55;returnedIncarnation=6})
            $rows.Add(@{kind='validatedWorkerReply';tick=$tick;requestId=55;incarnation=6;direction=$direction;contactAck=$true;contact=@{bodyId=7;beginTick=$tick-1;cueId=16}})
            $rows.Add(@{kind='committedCue';tick=$tick;id=16})
            foreach ($client in $a,$b) { $rows.Add(@{kind='publishCue';tick=$tick;id=16;peer=$client.Peer;epoch=$client.Epoch}) }
            $aLines.Add("client_cue local_us=$($i+3) epoch=4 tick=$tick id=16")
            $bLines.Add("client_cue local_us=$($i+3) epoch=5 tick=$tick id=16")
        }
    }
    $rows.Add(@{kind='hostStop';tick=$time+57;appExitCode=0;debt=0
        sessionClosed=$true;endpointStopped=$true;workerAtAppExit=$true;workerShutdown=$true})
    for ($i=0; $i -lt $rows.Count; $i++) { $rows[$i].sequence=$i+1 }
    $capture = @(@{kind='authorityCapture';schemaVersion=1;runId=71;sessionId=72;process=81}) +
        $rows.ToArray() + @(@{kind='end';complete=$true;stopComplete=$true;droppedRecords=0;incompleteTicks=0
            workerTelemetryDrops=0;lastTick=$time+57;written=$rows.Count;attempted=$rows.Count})
    $a.Lines=$aLines.ToArray()
    $b.Lines=$bLines.ToArray()
    @{
        Leg=$Leg; SegmentAnchorTick=$time; Identity=@{Run=71;Session=72;Host=81;Worker=82}
        AuthorityCapture=$capture; ClientA=$a; ClientB=$b; CallbackInventory=$nativeRows.ToArray()
        EligibilityByTarget=$eligibility
        WorkerStreams=@(@{process=82;pid=302;incarnation=6;Complete=$true;Dropped=0;Exit=0;rows=@(
            @{kind='worker_completion';schemaVersion=1;sequence=1;requestId='55';requestTick=$cueTick
                incarnation=6;pid=302;outcome='reply';direction=$direction;steps=1;hits=1;contactAck=1}
        )})
    }
}


function New-RP45Case([string] $Leg) {
    $fixture=New-RP35Fixture $Leg
    $projection=Read-RP21GameplayLeg @fixture
    $tick=$fixture.SegmentAnchorTick
    $native=$fixture.AuthorityCapture
    $stop=$native[-2]
    $end=$native[-1]
    $terminal=@{kind='gameplayTrialEnd';leg=$Leg;tick=$tick+57;result='finished';sequence=$stop.sequence}
    $stop.sequence++; $end.written++; $end.attempted++
    $fixture.AuthorityCapture=@($native[0..($native.Count-3)])+@($terminal,$stop,$end)
    $a=$fixture.ClientA
    $b=$fixture.ClientB
    $rows=@(for($i=0;$i -lt 7;$i++){
        $event=if($i -lt 5){$i}else{0}
        $a.Lines+=@('')
        @{
            Event=$event;Epoch=4;Sequence=$event+2;Target=$tick+12+$event;FormationRef=$event+1
            OccurrenceRef=if($i -lt 5){$i+11}else{$i+26};Kind=if($i -lt 5){'original'}else{'retry'}
            CompletionOrdinal=$i+1;Outcome=if($i -eq 6){'not_appended'}else{'appended'};SourceLine=$a.Lines.Count
        }
    })
    $a.Lines+=@('')
    $b.Lines+=@('')
    foreach ($row in $rows) {
        $a.Lines[$row.SourceLine-1]="client_trial_occurrence event=$($row.Event) epoch=4 sequence=$($row.Sequence) target_tick=$($row.Target) formation_ref=$($row.FormationRef) occurrence_ref=$($row.OccurrenceRef) kind=$($row.Kind) completion_ordinal=Some($($row.CompletionOrdinal)) result=$($row.Outcome)"
    }
    foreach ($mode in 'authored','passive') {
        $count = if ($mode -ceq 'authored') { 'formations=5 occurrences=7 pending=0 not_appended=1' } else {
            'formations=0 occurrences=0 pending=0 not_appended=0'
        }
        $client = if ($mode -ceq 'authored') { $a } else { $b }
        $client.Lines[-1]="client_trial_source_end segment_tick=$tick mode=$mode ledger=observed app_exit_ok=true pf1_closed=Some(true) $count missing_formations=0 unsubmitted_originals=0 unmatched_rows=0 formation_failures=0 unavailable_pairs=0 unmatched_completions=0 locally_accounted=true"
    }
    $w=@{
        HostFinish=@{Run=71;Session=72;Process=81;Leg=$Leg;Tick=$tick+57;Result='finished';SourceSequence=$terminal.sequence}
    }
    @{Projection=$projection;AuthorityCapture=$fixture.AuthorityCapture;ClientA=$a;ClientB=$b;Identity=$fixture.Identity
        SegmentAnchorTick=$tick;Witness=$w}
}
foreach($leg in 'zero','impaired'){
    $f=New-RP45Case $leg
    $r=Assert-LiveTrialOccurrenceClosure @f
    $copies=if($leg -ceq 'zero'){0}else{2}
    if($r.Status -cne 'proved' -or $r.ObservedOccurrences -ne 6 -or $r.KnownNotAppended -ne 1 -or
        $r.ObservedCopies -ne $copies){throw "Wrong $leg reconciliation"}
    "$leg => six observed occurrences, one known non-append, $copies copies"
}
$controls=@(
    @{Name='missing selected finish';Expected='unavailable: Missing selected terminal or local occurrence evidence';Change={param($f)$f.Witness.Remove('HostFinish')}}
    @{Name='ordinary stop substitution';Expected='unavailable: No original selected Host finish row';Change={param($f)$f.Witness.HostFinish.SourceSequence++}}
    @{Name='no delivery observation';Expected='unavailable: Local append lacks its independent raw observation';Change={
        param($f)$f.ClientA.Lines[-2]=$f.ClientA.Lines[-2].Replace('not_appended','appended');$f.ClientA.Lines[-1]=$f.ClientA.Lines[-1].Replace('not_appended=1','not_appended=0')
    }}
    @{Name='raw from known failed append';Expected='Observed raw occurrence differs from local append';Change={
        param($f)$f.ClientA.Lines[-3]=$f.ClientA.Lines[-3].Replace('result=appended','result=not_appended');$f.ClientA.Lines[-1]=$f.ClientA.Lines[-1].Replace('not_appended=1','not_appended=2')
    }}
    @{Name='unknown local outcome';Expected='unavailable: Local append outcome unresolved';Change={
        param($f)$f.ClientA.Lines[-3]=$f.ClientA.Lines[-3].Replace('completion_ordinal=Some(6) result=appended','completion_ordinal=None result=unknown')
    }}
    @{Name='pending completion';Expected='unavailable: Local app, capture or occurrence accounting incomplete';Change={param($f)$f.ClientA.Lines[-1]=$f.ClientA.Lines[-1].Replace('pending=0','pending=1')}}
    @{Name='copy substituted with retry';Expected='Collected release or copy lost its original observed occurrence';Change={
        param($f)(@($f.AuthorityCapture | Where-Object {$_.eventKind -ceq 'collected' -and $_.copy -eq 1})[0]).occurrenceRef=31
    }}
    @{Name='missing final B';Expected='unavailable: Missing final B observation';Change={param($f)$f.Projection.Coverage.B=$f.Projection.Coverage.B[0..56]}}
)
foreach($control in $controls){
    $f=New-RP45Case impaired
    & $control.Change $f
    $actual=try{
        $r=Assert-LiveTrialOccurrenceClosure @f
        if($r.Status -ceq 'proved'){'proved'}else{"unavailable: $($r.Reason)"}
    }catch{$_.Exception.Message}
    if($actual -cne $control.Expected){throw "$($control.Name) expected [$($control.Expected)], got [$actual]"}
    "$($control.Name) => $actual"
}
