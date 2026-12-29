#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$original=$legs[$leg]
$rows=Read-SH29Lines $original.Worker Worker
$completions=@($rows[0..($rows.Count-2)])
$footer=$rows[-1]
$stale=New-SH29WorkerCase $original "$leg-stale" $rows
[IO.File]::AppendAllText($stale.Worker.Path," ")
Expect-SH29Failure 'Worker original bytes differ' { New-SH29Leg $leg $stale }
"PASS $leg stale worker bytes refused"
