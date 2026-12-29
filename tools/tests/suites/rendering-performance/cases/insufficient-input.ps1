param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Manifest.clients[1].inputSamples = 3
Assert-PerformanceReport $Manifest $Captures -Client Unavailable -ClientReason 'Input-to-visible sample count differs from the frozen requirement.'
