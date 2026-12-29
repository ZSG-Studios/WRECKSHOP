param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Manifest.evidence.gatesFrozen = $false
$reason = 'Independent prerequisite evidence missing: gatesFrozen.'
Assert-PerformanceReport $Manifest $Captures -Server Unavailable -ServerReason $reason -Client Unavailable -ClientReason $reason
