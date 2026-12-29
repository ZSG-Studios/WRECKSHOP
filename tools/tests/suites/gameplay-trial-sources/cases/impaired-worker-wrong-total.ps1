#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$original=$legs[$leg]
$rows=Read-SH29Lines $original.Worker Worker
$completions=@($rows[0..($rows.Count-2)])
$footer=$rows[-1]
$name='wrongTotal'
$fixture=New-SH29WorkerCase $original "$leg-$name" ($completions+@(Copy-SH29WorkerRow $footer writtenRecords ($completions.Count+1)))
Expect-SH29Failure 'Incomplete producer accounting' { New-SH29Leg $leg $fixture }
"PASS $leg worker $name refused"
