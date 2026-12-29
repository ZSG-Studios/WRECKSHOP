#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$original=$legs[$leg]
$rows=Read-SH29Lines $original.Worker Worker
$completions=@($rows[0..($rows.Count-2)])
$footer=$rows[-1]
$part=New-SH29Leg $leg $original
$result=$part.Bundle.WorkerStreams[0].rows
if ((ConvertTo-Json -InputObject $result -Depth 64 -Compress) -cne
    (ConvertTo-Json -InputObject $completions -Depth 64 -Compress) -or
    (Get-FileHash -LiteralPath $original.Worker.Path).Hash -cne $original.Worker.Sha256) {
    throw "$leg changed original bytes or projected completion rows"
}
"PASS $leg original worker bytes and completions preserved"
