param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

Set-PerformanceSample $Captures.B 101 @{ presentIntervalNs = @{ value = 1000000000 } }
$report = Assert-PerformanceReport $Manifest $Captures -Client Fail -ClientReason 'Presentation timing does not cover the complete sample window.'
$ledger = $report.normalClient.processes[1].stallLedger
if ($ledger.Count -ne 1 -or $ledger[0].source -ne 'presentIntervalNs' -or $ledger[0].id -ne 1000 -or
    $ledger[0].durationNs -ne 1000000000) { throw 'One-second stall is missing or incorrectly attributed.' }
$report
