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
    $row.receiveEndOffsetNs=$offsetBase
    $row.sendEndOffsetNs=$offsetBase+1050
    $row.probeArmed=$true
    foreach ($dim in '2d','3d') {
        $ctx=$solveContexts[$dim]
        foreach ($edge in 'Before','After') {
            $row["probe$edge$dim"]=@{contextEntity=$ctx.Context;probeEntity=$ctx.Probe;bodyHandle=$ctx.BodyHandle
                xMetres=$row["committed$edge"]*0.01;lastReportedSubsteps=1}
        }
    }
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

function Refuse($Name,$Reason,[scriptblock]$Case) {
    $fault=try{$null=& $Case;''}catch{$_.Exception.Message}
    if(!$fault.Contains($Reason)){throw "$Name unexpected [$fault]"}
    "PASS $Name"
}

$pause=New-Update 1 100L 0 0 0
$resume=New-Update 2 1000000100L 0 0 0
foreach($row in $pause,$resume){
    $row.driver.sessionMode='Solo';$row.driver.sharedEndpoints=0;$row.fixedOverstepAfterNs=100L
}
$pause.driver.paused=$true;$resume.driver.pausedElapsedNs=1000000000L

$clientLines[2]='{"kind":"gap","firstSequence":2,"lastSequence":3}'
$clientLines+='{"kind":"end","attempted":3,"written":1,"droppedRecords":2}'
$loss=Read-H11RoleCapture $clientLines $manifest @{process=4} client

$phase=$updates[2].fixedPhases[0]

$hold=$updates[1].h11Hold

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

function Confirm-FixtureOccurrence([string] $Label, [string] $Reason = '', [bool] $InsideConfirmation = $true, [bool] $InsideExtraction = $true) {
    $wire=New-ClosedH11Bytes
    $pin=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($wire))
    $lines=@($native | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 5 })
    if ($Reason) {
        Refuse $Label $Reason { Confirm-H11CorrelatedRoleWindow $wire $pin $authority $lines @($extract) $updateHeader $control $solveContexts $witness $scope }
        return
    }
    $report=Confirm-H11CorrelatedRoleWindow $wire $pin $authority $lines @($extract) $updateHeader $control $solveContexts $witness $scope
    if ($report.Hold.WaitNs -ne 1002000000L -or $report.CatchupArrivals -ne 1 -or $report.FinalDebt -ne 0 -or
        $report.Occurrence.ConfirmationInside -ne $InsideConfirmation -or
        $report.Occurrence.ExtractionInside -ne $InsideExtraction) {
        throw "Unexpected composed H11 occurrence for $Label."
    }
    "PASS $Label"
}
