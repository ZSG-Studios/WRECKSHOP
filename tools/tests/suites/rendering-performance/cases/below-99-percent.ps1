param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Captures.B = Get-PerformanceDeadlineFixture $Cache
Set-PerformanceSample $Captures.B 38 @{ presentIntervalNs = @{ value = 33333334 } }
Assert-PerformanceReport $Manifest $Captures -Client Fail -ClientReason 'Presentation cadence, stall or input latency gate failed.'
