param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

Set-PerformanceSample $Captures.B 101 @{ presentIntervalNs = @{ unavailable = 'unsupported' } }
$row = ConvertFrom-Json -AsHashtable $Captures.B[101]
$before = ConvertFrom-Json -AsHashtable $Captures.B[100]
$after = ConvertFrom-Json -AsHashtable $Captures.B[102]
$before.presentIntervalNs.value = 34000000
$after.presentIntervalNs.value = 34000000
$partial = @{ verdict = 'Unavailable' }
Test-ClientPerformance @{ rows = @($before, $row, $after) } $Manifest $Manifest.clients[1] $partial
if ($partial.verdict -cne 'Unavailable' -or $partial.deadlineMissClusters.Count -ne 2) {
    throw 'Missing presentation evidence joined two separate deadline misses.'
}
$row.appIntervalNs.value = 0
Assert-PerformanceRefusal 'Application interval must be positive.' {
    Test-ClientPerformance @{ rows = @($row) } $Manifest $Manifest.clients[1] @{}
}
Assert-PerformanceReport $Manifest $Captures -Client Unavailable -ClientReason 'Required frame measurements are unavailable.'
