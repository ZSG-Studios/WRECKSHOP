#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$leg='impaired'
$original=$legs[$leg]
$rows=Read-SH29Lines $original.Worker Worker
$completions=@($rows[0..($rows.Count-2)])
$footer=$rows[-1]
$unterminated=New-SH29WorkerCase $original "$leg-unterminated" $rows -WithoutTerminalLf
Expect-SH29Failure 'Incomplete observation log line' {
    Read-ObservationLog $root ([IO.Path]::GetFileName($unterminated.Worker.Path))
}
Expect-SH29Failure 'Incomplete observation log line' { New-SH29Leg $leg $unterminated }
"PASS $leg correctly pinned worker footer without terminal LF refused by both readers"
