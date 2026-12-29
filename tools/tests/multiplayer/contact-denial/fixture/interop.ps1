#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
. "$PSScriptRoot/cases.ps1"

function New-ContactPhysicalFixture {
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
    $f
}
