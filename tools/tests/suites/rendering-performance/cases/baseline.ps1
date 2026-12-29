param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$report = Assert-PerformanceReport $Manifest $Captures
if ($report.headlessServer.window.completed -ne 3600 -or
    $report.headlessServer.headroomTarget -ne 'Pass' -or
    $report.normalClient.processes[1].metrics.gpuTimeNs.unavailable.unsupported -ne 3600) {
    throw 'Unexpected baseline timing counts.'
}
$report
