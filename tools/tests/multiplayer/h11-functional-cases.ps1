#Requires -Version 7.2
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../live/performance.ps1"
. "$PSScriptRoot/../../live/h11-functional.ps1"
$solveContexts=@{'2d'=@{Context=23;Probe=33;BodyHandle=@(1,2)};'3d'=@{Context=24;Probe=34;BodyHandle=@(3,4)}}
function New-Update($id,$ns,$due,$before,$after) {
    @{
        kind='authorityUpdate'; update=$id; due=$due; committedBefore=$before; committedAfter=$after
        fixedStarted=$after-$before; fixedFinished=$after-$before; timelineBefore=$before; timelineAfter=$after
        driver=@{sessionPhase='Open';sessionMode='Shared';sharedEndpoints=2;clockOriginNs=0L;sampleNs=$ns
            pausedElapsedNs=0L;paused=$false;admittedVisits=$after-$before}
    }
}
$updates=@((New-Update 4 1000000000L 60 59 60),(New-Update 5 2000000000L 120 60 68))
for($i=0;$i -lt 7;$i++){
    $first=68+($i*8);$last=[Math]::Min($first+8,121)
    $updates+=New-Update (6+$i) 2016666667L 121 $first $last
}
$updateHeader=@{kind='authorityUpdateCapture';schemaVersion=1;runId=90;sessionId=92;process=3}
foreach($row in $updates){
    $row.fixedOverstepBeforeNs=0L;$row.fixedOverstepAfterNs=0L
    $offsetBase=if ($row.update -eq 5) { 1003000100L } else { 0L }
    $row.fixedBeforeOffsetNs=$offsetBase+1;$row.fixedAfterOffsetNs=$offsetBase+1000;$row.updateEndOffsetNs=$offsetBase+1100
    $row.fixedPhases=@(for($i=1;$i -le $row.fixedStarted;$i++){
        $phase=@{visit=$i;tick=$row.committedBefore+$i;timelineTick=$row.timelineBefore+$i}
        $offset=$offsetBase+$i*20
        foreach($field in 'beginOffsetNs','collectEndOffsetNs','prepareEndOffsetNs','exchangeEndOffsetNs',
            'decideEndOffsetNs','simulateEndOffsetNs','writeback2dEndOffsetNs','step3dEndOffsetNs','writeback3dEndOffsetNs',
            'finishEndOffsetNs','publishEndOffsetNs','endOffsetNs'){
            $phase[$field]=$offset++
        }
        foreach($dim in '2d','3d'){
            $ctxProbe=$solveContexts[$dim]
            $beforeOffset=if($dim -ceq '2d'){$phase.simulateEndOffsetNs}else{$phase.writeback2dEndOffsetNs}
            $afterOffset=if($dim -ceq '2d'){$phase.writeback2dEndOffsetNs}else{$phase.step3dEndOffsetNs}
            $phase["probeBefore$dim"]=@{offsetNs=$beforeOffset;sample=@{contextEntity=$ctxProbe.Context
                probeEntity=$ctxProbe.Probe; bodyHandle=$ctxProbe.BodyHandle; xMetres=($phase.tick-1)*0.01;lastReportedSubsteps=1}}
            $phase["probeAfter$dim"]=@{offsetNs=$afterOffset;sample=@{contextEntity=$ctxProbe.Context
                probeEntity=$ctxProbe.Probe; bodyHandle=$ctxProbe.BodyHandle; xMetres=$phase.tick*0.01;lastReportedSubsteps=1}}
        }
        $phase
    })
}
# Sink origin differs from Time<Real>. The independently authored wait is 1.002 s.
$updates[1].startNs=7001000000L
$updates[1].updateEndOffsetNs=1004001500L
$updates[1].h11Hold=@{anchorNs=7000000000L;beganNs=7002000000L;resumedNs=8004000000L}

$manifest=@{runId=90;sessionId=92}
$authorityLines=@('{"kind":"capture","schemaVersion":1,"runId":90,"sessionId":92,"process":3,"role":"authority"}')
$seq=0
foreach($tick in 60..121){
    $seq++
    $due=if($tick -eq 60){60}elseif($tick -le 68){120}else{121}
    $authorityLines+='{"kind":"tick","sequence":'+$seq+',"elapsedNs":'+$seq+',"tick":'+$tick+',"completed":'+$tick+',"scheduled":'+$due+',"debt":'+($due-$tick)+'}'
}
$authorityLines+='{"kind":"end","attempted":62,"written":62,"droppedRecords":0}'
$authority=Read-H11RoleCapture $authorityLines $manifest @{process=3} authority
$clientLines=@('{"kind":"capture","schemaVersion":1,"runId":90,"sessionId":92,"process":4,"role":"client"}',
    '{"kind":"frame","sequence":1,"elapsedNs":3500000000,"frame":77,"epoch":1,"confirmedTick":67,"appIntervalNs":{"value":1000000000}}',
    '{"kind":"end","attempted":1,"written":1,"droppedRecords":0}')
$client=Read-H11RoleCapture $clientLines $manifest @{process=4} client
$control=@{Run=90;Session=92;AuthorityProcess=3;ClientProcess=4;ObservationRef='synthetic-independent-stall-boundaries';StallUpdate=5;ClientFrame=77;ConfirmedTick=67; ClientExtraction=@{Status='queued';SourceRef='synthetic-extraction';Process=4;Pf1Frame=77;BevyFrame=197;Epoch=1;ConfirmedTick=67}}
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if($result.Owed -ne 60 -or $result.CatchupArrivals -ne 1 -or $result.FinalDebt -ne 0){throw 'Inert original window mismatch'}
'PASS composed original role wire rows, tick identity, carry and recovery'
function Refuse($Name,$Reason,[scriptblock]$Case) {
    $fault=try{$null=& $Case;''}catch{$_.Exception.Message}
    if(!$fault.Contains($Reason)){throw "$Name unexpected [$fault]"}
    "PASS $Name"
}
Refuse 'missing injection occurrence' 'control or complete' {Confirm-H11RoleWindow $updates $authority $client $updateHeader @{} $solveContexts}
$control.ClientFrame=78
Refuse 'foreign client frame' 'affected H11 client frame' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$control.ClientFrame=77
$updates[1].timelineAfter--
Refuse 'independent timeline mismatch' 'Lightyear visits' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[1].timelineAfter++
$authority.samples[8].debt--
Refuse 'false tick recorder debt' 'recorder disagrees' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$authority.samples[8].debt++
$pause=New-Update 1 100L 0 0 0
$resume=New-Update 2 1000000100L 0 0 0
foreach($row in $pause,$resume){
    $row.driver.sessionMode='Solo';$row.driver.sharedEndpoints=0;$row.fixedOverstepAfterNs=100L
}
$pause.driver.paused=$true;$resume.driver.pausedElapsedNs=1000000000L
if((Confirm-H11SoloPause $pause $resume).Owed -ne 0){throw 'Solo pause unexpectedly charged'}
'PASS exact intentional solo pause retains fractional carry'
$resume.fixedOverstepAfterNs=101L
Refuse 'changed solo carry' 'absolute clock or fixed overstep' {Confirm-H11SoloPause $pause $resume}
$clientLines[2]='{"kind":"gap","firstSequence":2,"lastSequence":3}'
$clientLines+='{"kind":"end","attempted":3,"written":1,"droppedRecords":2}'
$loss=Read-H11RoleCapture $clientLines $manifest @{process=4} client
$result=Confirm-H11PressureGap $loss 2 3
if($result.Window -cne 'Unavailable' -or $result.DroppedRecords -ne 2){throw 'Missing invalidation'}
'PASS exact writer gap invalidates affected sequence window'
Refuse 'pressure with absent gap' 'no reconciled affected gap' {Confirm-H11PressureGap $client 1 1}

$authority.samples[9].debt--
Refuse 'intermediate tick misreported' 'recorder disagrees' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$authority.samples[9].debt++
$updates[2].timelineBefore++;$updates[2].timelineAfter++
Refuse 'adjacent timeline offset' 'updates are discontinuous' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[2].timelineBefore--;$updates[2].timelineAfter--
$updates[2].fixedOverstepBeforeNs++
Refuse 'adjacent overstep discontinuity' 'updates are discontinuous' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[2].fixedOverstepBeforeNs--
$updates[2].fixedPhases[1].endOffsetNs=1
Refuse 'fixed phase reordered' 'phase order differs' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[2].fixedPhases[1].endOffsetNs=51
$updates[2].fixedPhases[1].probeAfter3d.sample.lastReportedSubsteps=0
Refuse 'missing per-tick 3D solve' '3d solve count differs' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[2].fixedPhases[1].probeAfter3d.sample.lastReportedSubsteps=1
$updates[3].driver.paused=$true
Refuse 'unexpected pause during recovery' 'mode or pause differs' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[3].driver.paused=$false
$client.Identity.Process=5
Refuse 'foreign capture with same frame and tick' 'cross-role producer identities differ' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$client.Identity.Process=4
$pause.due=1;$resume.due=1;$resume.fixedOverstepAfterNs=100L
Refuse 'equal but false solo endpoint debt' 'absolute clock or fixed overstep' {Confirm-H11SoloPause $pause $resume}

$client.samples[0].appIntervalNs.value=16666667L
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if($result.Owed -ne 60){throw 'Responsive original frame changed Host verdict'}
'PASS responsive client frame during original Host stall'
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if($result.Owed -ne 60){throw 'Delayed confirmation changed Host verdict'}
'PASS delayed original confirmation with exact extraction association'
$control.ClientExtraction.Status='dropped'
Refuse 'dropped render association' 'render-extraction association' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$control.ClientExtraction.Status='queued'
$phase=$updates[2].fixedPhases[0]
$x=$phase.probeAfter2d.sample.xMetres
$phase.probeAfter2d.sample.xMetres=$phase.probeBefore2d.sample.xMetres
Refuse 'cached substep without actual translation' 'not one fixed integration' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$phase.probeAfter2d.sample.xMetres=$x
$phase.probeBefore3d.sample.probeEntity=99
Refuse 'substituted original before-probe' 'differs in Probe' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}

# Restore the prior negative fixture, then perturb one hold input at a time.
$phase.probeBefore3d.sample.probeEntity=34
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if ($result.Hold.WaitNs -ne 1002000000L -or $result.Hold.ResidualNs -ne 4000000L -or
    $result.Hold.NextAdvanceNs -ne 16666667L -or $result.CatchupArrivals -ne 1 -or $result.FinalDebt -ne 0) {
    throw 'Real wait, residual, next advancement or recovery mismatch.'
}
'PASS distinct Sink wait and driver durations preserve residual and new arrival'
$hold=$updates[1].h11Hold
$updates[1].Remove('h11Hold')
Refuse 'removed native hold with unchanged ticks' 'exactly one EN67 hold' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[2].h11Hold=$hold
Refuse 'shifted hold to next update' 'exactly one EN67 hold' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[2].Remove('h11Hold')
$updates[1].h11Hold=$hold
$updates[0].h11Hold=$hold.Clone()
Refuse 'duplicate hold across original updates' 'exactly one EN67 hold' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$updates[0].Remove('h11Hold')
$foreignHeader=$updateHeader.Clone()
$foreignHeader.sessionId=93
Refuse 'borrowed hold from foreign original recorder' 'cross-role producer identities differ' {Confirm-H11RoleWindow $updates $authority $client $foreignHeader $control $solveContexts}
$hold.beganNs=6999000000L
Refuse 'borrowed stamp before original update start' 'hold order or elapsed wait' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$hold.beganNs=7002000000L
$hold.resumedNs=8001999999L
Refuse 'short native elapsed wait despite full sampled second' 'hold order or elapsed wait' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$hold.resumedNs=8005001501L
Refuse 'resume after original update end' 'hold order or elapsed wait' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$hold.resumedNs=8004000000L
$hold.anchorNs=6980000000L
Refuse 'next update omits native hold residual despite recovery' 'omits real hold residual' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$hold.anchorNs=@(7000000000L)
Refuse 'wrapped native hold anchor' 'unsigned integer for anchorNs' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
$hold.anchorNs=7000000000L

# Serialize a complete capture with three earlier rows and a later update outside the
# chosen recovery window. The strict decoder owns counter and footer accounting.
function New-ClosedH11Bytes {
    $rows=@($updateHeader)
    foreach ($id in 1..3) { $rows+=@{kind='authorityUpdate';update=$id} }
    $rows+=$updates
    $rows+=$later
    $rows+=@{kind='end';attempted=13;written=13;droppedRecords=0}
    [Text.Encoding]::UTF8.GetBytes((($rows | ForEach-Object { ConvertTo-Json -InputObject $_ -Depth 12 -Compress }) -join "`n"))
}
$later=@{kind='authorityUpdate';update=13}
$originalBytes=New-ClosedH11Bytes
$originalPin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($originalBytes))
$result=Confirm-H11ClosedRoleWindow $originalBytes $originalPin $authority $client $updateHeader $control $solveContexts
if ($result.Hold.WaitNs -ne 1002000000L -or $result.CatchupArrivals -ne 1 -or $result.FinalDebt -ne 0) { throw 'Original byte-backed recovery mismatch.' }
'PASS lossless byte-backed original window through first zero debt'
$later.h11Hold=$hold.Clone()
$borrowedBytes=New-ClosedH11Bytes
$borrowedPin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($borrowedBytes))
Refuse 'substitute byte stream against original pin' 'source digest mismatch' {Confirm-H11ClosedRoleWindow $borrowedBytes $originalPin $authority $client $updateHeader $control $solveContexts}
Refuse 'duplicate native hold after first zero debt' 'exactly one EN67 hold' {Confirm-H11ClosedRoleWindow $borrowedBytes $borrowedPin $authority $client $updateHeader $control $solveContexts}

$later.Remove('h11Hold')
$hold.resumedNs=8004010000L
$lateBytes=New-ClosedH11Bytes
$latePin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($lateBytes))
Refuse 'resume after original fixed processing' 'hold resumes after fixed processing starts' {Confirm-H11ClosedRoleWindow $lateBytes $latePin $authority $client $updateHeader $control $solveContexts}
$hold.resumedNs=8004000000L

# Exercise SH47 through the complete original native hold plus both active solves.
$expectedOccurrence=[ordered]@{
    'inside'=''; 'earlier confirmation'=''; 'later extraction'=''
    'foreign client source'='Foreign source'; 'foreign QPC domain'='Foreign source'
    'missing owner binding'='Missing independently established H11 clock domain'
    'absent frame stamp'='unsigned integer for frame'
    'frame after resume'='PF1 outside observed hold'
    'different extraction key'='Unmatched native extraction'
    'different selected frame sequence'='Wrong frame sequence'
    'different selected confirmation sequence'='Unmatched confirmation'
    'array-wrapped confirmation tick'='unsigned integer for confirmationTick'
    'duplicate QPC bracket outside recovery'='one QPC bracket'
    'wrong current process'='Capture identity mismatch'
}
foreach ($case in $expectedOccurrence.Keys) {
    $updates[1].h11BeginQpc=700L
    $updates[1].h11ResumeQpc=1000L
    $scope=@{DomainRef='synthetic-qpc';UpdateRef='synthetic-update-source';ClientRef='synthetic-client-source';ExtractionRef='synthetic-extraction';ObservationRef=$control.ObservationRef}
    $witness=$scope+$(@{Run=90;Session=92;AuthorityProcess=3;ClientProcess=4;StallUpdate=5;ClientFrame=77
        ConfirmedTick=59;FrameSequence=2;ConfirmationSequence=1;ExtractionLine=1})
    $native=@(
        @{kind='capture';role='client';schemaVersion=1;runId=90;sessionId=92;process=4},
        @{kind='link';phase='clientConfirmed';sequence=1;elapsedNs=5;tick=59;epoch=1;h11Qpc=710},
        @{kind='frame';frame=77;sequence=2;elapsedNs=6;confirmedTick=59;epoch=1;h11Qpc=800;appIntervalNs=@{value=16666667}},
        @{kind='end';attempted=2;written=2;droppedRecords=0}
    )
    $extract='client_render_extraction bevy_frame=197 screen=Movement epoch=Some(1) confirmed_tick=Some(59) owner=None pf1_frame=Some(77) pf1_status=queued h11_extract_qpc=900'
    switch ($case) {
        'earlier confirmation' { $native[1].h11Qpc=690 }
        'later extraction' { $extract=$extract.Replace('=900','=1010') }
        'foreign client source' { $scope.ClientRef='foreign' }
        'foreign QPC domain' { $scope.DomainRef='other' }
        'missing owner binding' { $scope=$null }
        'absent frame stamp' { $native[2].Remove('h11Qpc') }
        'frame after resume' { $native[2].h11Qpc=1010 }
        'different extraction key' { $extract=$extract.Replace('(77)','(78)') }
        'different selected frame sequence' { $witness.FrameSequence=1 }
        'different selected confirmation sequence' { $witness.ConfirmationSequence=2 }
        'array-wrapped confirmation tick' { $native[1].tick=@(59) }
        'duplicate QPC bracket outside recovery' { $later.h11BeginQpc=701L }
        'wrong current process' { $native[0].process=8 }
    }
    $wire=New-ClosedH11Bytes
    $pin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($wire))
    $lines=@($native | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 5 })
    if ($expectedOccurrence[$case]) {
        Refuse $case $expectedOccurrence[$case] { Confirm-H11CorrelatedRoleWindow $wire $pin $authority $lines @($extract) $updateHeader $control $solveContexts $witness $scope }
    } else {
        $report=Confirm-H11CorrelatedRoleWindow $wire $pin $authority $lines @($extract) $updateHeader $control $solveContexts $witness $scope
        if ($report.Hold.WaitNs -ne 1002000000L -or $report.CatchupArrivals -ne 1 -or $report.FinalDebt -ne 0 -or
            $report.Occurrence.ConfirmationInside -ne ($case -ne 'earlier confirmation') -or
            $report.Occurrence.ExtractionInside -ne ($case -ne 'later extraction')) {
            throw "Unexpected composed H11 occurrence for $case."
        }
        "PASS $case"
    }
    $later.Remove('h11BeginQpc')
}

# Preserve the independent AD36 interior visit and capability disproofs.
$visit=$updates[2].fixedPhases[0]
foreach ($space in '2d','3d') {
    $before=$visit["probeBefore$space"].sample
    $after=$visit["probeAfter$space"].sample
    $saved=$after.xMetres
    $after.xMetres=$before.xMetres
    Refuse "AD36 stationary $space at interior visit" 'not one fixed integration' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
    $after.xMetres=$saved
}
$visit.timelineTick++
Refuse 'AD36 displaced timeline visit' 'fixed phase source identity differs' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
$visit.timelineTick--
$kept=$authority.samples
$authority.samples=@($kept | Where-Object tick -ne 69)
Refuse 'AD36 missing interior tick' 'recorder disagrees' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
$authority.samples=@($kept)+@($kept | Where-Object tick -eq 69)
Refuse 'AD36 duplicate interior tick' 'Duplicate original tick identity' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
$authority.samples=$kept
$control.ClientExtraction.Epoch=2
Refuse 'AD36 mismatched extraction epoch' 'render-extraction association' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
$control.ClientExtraction.Epoch=1
$control.ClientExtraction.Pf1Frame=78
Refuse 'AD36 mismatched PF1 key' 'render-extraction association' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
$control.ClientExtraction.Pf1Frame=77
Refuse 'AD36 original capture loss' 'control or complete client capture' { Confirm-H11RoleWindow $updates $authority $loss $updateHeader $control $solveContexts }
