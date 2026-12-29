param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

for ($index = 2; $index -le 38; $index++) {
    Set-PerformanceSample $Captures.server $index @{ criticalWorkNs = @{ value = 13333334 } }
}
$report = Assert-PerformanceReport $Manifest $Captures
if ($report.headlessServer.headroomTarget -cne 'Fail') { throw 'Expected separate headroom failure.' }
$report
