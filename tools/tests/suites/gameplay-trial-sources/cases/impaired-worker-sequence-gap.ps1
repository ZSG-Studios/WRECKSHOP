#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$original=$legs[$leg]
$rows=Read-SH29Lines $original.Worker Worker
$completions=@($rows[0..($rows.Count-2)])
$footer=$rows[-1]
$wrongSequence=@($completions)
$wrongSequence[0]=Copy-SH29WorkerRow $completions[0] sequence 2
$name='sequence'
$fixture=New-SH29WorkerCase $original "$leg-$name" ($wrongSequence+@($footer))
Expect-SH29Failure 'Missing or repeated producer sequence' { New-SH29Leg $leg $fixture }
"PASS $leg worker $name refused"
