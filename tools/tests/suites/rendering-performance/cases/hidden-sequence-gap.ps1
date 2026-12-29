param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

# The declared gap explains a single missing tick. It cannot cover a later identity jump.
$prefix = $Captures.server.GetRange(0, 24)
$prefix[21] = '{"kind":"gap","firstSequence":21,"lastSequence":21}'
Set-PerformanceSample $prefix 23 @{ tick = 923; completed = 923; scheduled = 923 }
Assert-PerformanceRefusal 'Duplicate or nonconsecutive tick identity.' {
    Read-PerformanceCapture $prefix $Manifest $Manifest.authority authority
}

$Captures.server.RemoveAt(21)
Assert-PerformanceReport $Manifest $Captures -Server Fail -ServerReason 'Nonconsecutive capture sequence.'
