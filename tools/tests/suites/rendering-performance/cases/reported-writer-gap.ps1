param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$Captures.server[21] = '{"kind":"gap","firstSequence":21,"lastSequence":21}'
$Captures.server[$Captures.server.Count - 1] = '{"kind":"end","attempted":3601,"written":3600,"droppedRecords":1}'
Assert-PerformanceReport $Manifest $Captures -Server Unavailable -ServerReason 'Capture contains dropped records.'
