#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$original=$legs[$leg]
$rows=Read-SH29Lines $original.Worker Worker
$completions=@($rows[0..($rows.Count-2)])
$footer=$rows[-1]
$name='duplicate'
$fixture=New-SH29WorkerCase $original "$leg-$name" ($completions+@($footer,$footer))
Expect-SH29Failure 'Unexpected row before final worker footer' { New-SH29Leg $leg $fixture }
"PASS $leg worker $name refused"
