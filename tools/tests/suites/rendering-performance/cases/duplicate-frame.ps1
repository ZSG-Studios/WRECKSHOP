param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

Set-PerformanceSample $Captures.B 101 @{ frame = 999 }
Assert-PerformanceReport $Manifest $Captures -Client Fail -ClientReason 'Duplicate or nonconsecutive frame identity.'
