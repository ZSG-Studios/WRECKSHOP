param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Manifest.clients[1].startNs += 100000000
Assert-PerformanceReport $Manifest $Captures -Client Unavailable -ClientReason 'The fixed 60-second window is not covered.'
