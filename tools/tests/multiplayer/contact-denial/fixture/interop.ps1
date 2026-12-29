#Requires -Version 7.2
# Pure interop check. Dot-source only the peer projection and the local synthetic definitions.
param([string] $PhysicalReader="$PSScriptRoot/../PH39/physical-authority.ps1")
$ErrorActionPreference='Stop'
. $PhysicalReader
. "$PSScriptRoot/cases.ps1"
$f=New-CueSample
$rows=@()
$x=-100
$positions=@{60=-90;61=-80;62=-70;63=-60;80=-70;81=-80;82=-90;100=-80;101=-70;102=-60;103=-50}
foreach($i in 59..110){
    $before=$x
    if ($positions.ContainsKey($i)) { $x=$positions[$i] }
    $hits=if($i -lt 63){0}elseif($i -lt 102){1}else{2}
    if($i -eq 103){$rows+=$f.Journal.Rows[2..5]}
    $rows+=@{kind='laneCommit';tick=1000L+$i;began=($i -in 63,102);ended=($i -eq 82)
        overlapping=(($i -ge 63 -and $i -lt 82) -or $i -ge 102);snapshotStatus='observed'
        beforeXMm=$before;afterXMm=$x;contacts=$hits
        snapshot=@{bodyId=17;owner=71;positionMm=@($x,0,0);contacts=$hits}}

}
$rows+=@{kind='hostStop';tick=1110;appExitCode=0}
for($i=0;$i -lt $rows.Count;$i++){$rows[$i].sequence=$i+1}
$f.Journal.Rows=$rows
$f.Journal.Footer=@{kind='end';complete=$true;stopComplete=$true;attempted=57;written=57
    droppedRecords=0;incompleteTicks=0;workerTelemetryDrops=0;lastTick=1110}
$physical=Convert-LiveContactPhysicalAuthority -Binding $f.Binding -Journal $f.Journal
$f.Authority=$physical.Authority
$projection=Read-ContactCueProjection @f
if($physical.Authority.Count -ne 52 -or $physical.Authority[4].EdgeRef -cne 'authority:5' -or
   ($projection.Cues.BeginRef -join ',') -cne 'authority:44,authority:44,authority:44' -or
   $projection.ContactSequence -ne 45 -or $projection.Cues[0].SourceRef -cne 'authority:46' -or
   $projection.Deliveries.A.PublishSequence -ne 47 -or $projection.Deliveries.B.PublishSequence -ne 48 -or
   $projection.GuestVerdict -cne 'Missing-Daybreak'){throw 'Physical/cue interop differs'}
'PASS PH39 52 rows, restored edge 44, contact 45, cue 46, publications 47/48, lane 49, no guest evidence'
