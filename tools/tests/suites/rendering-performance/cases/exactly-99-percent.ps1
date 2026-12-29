param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Captures.B = Get-PerformanceDeadlineFixture $Cache
$report = Assert-PerformanceReport $Manifest $Captures
if ($report.normalClient.processes[1].onTime -ne 3564) { throw 'Unexpected 99% boundary count.' }
$report
