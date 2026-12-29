param($Manifest, $Roles)

# Grade both originals independently against the same frozen profile.
foreach ($client in $Roles.clients) {
    Complete-ClientPerformance $client $Manifest
    Write-Host "PF1 client $($client.process) $($client.verdict), $($client.onTime)/$($client.metrics.presentIntervalNs.samples) frames on time, input p95 $($client.metrics.inputToVisibleNs.statisticsNs.p95) ns."
    $client
}
