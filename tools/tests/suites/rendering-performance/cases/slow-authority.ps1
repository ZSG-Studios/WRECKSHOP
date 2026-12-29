param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

for ($index = 2; $index -le 38; $index++) {
    Set-PerformanceSample $Captures.server $index @{ criticalWorkNs = @{ value = 16666667 } }
}
Assert-PerformanceReport $Manifest $Captures -Server Fail -ServerReason 'Critical-work p99 exceeds one tick.'
