param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

Set-PerformanceSample $Captures.B 101 @{ inputToVisibleNs = @{ value = 151000000 } }
Assert-PerformanceReport $Manifest $Captures -Client Fail -ClientReason 'Presentation cadence, stall or input latency gate failed.'
