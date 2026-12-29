param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Captures.server.RemoveAt($Captures.server.Count - 1)
Assert-PerformanceReport $Manifest $Captures -Server Unavailable -ServerReason 'Capture is missing its completion footer.'
