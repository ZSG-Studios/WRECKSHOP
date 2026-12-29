param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

$wrapped = '[' + $Captures.B[0] + ']'
Assert-PerformanceRefusal 'Expected a typed capture object.' {
    Read-PerformanceCapture @($wrapped) $Manifest $Manifest.clients[1] client
}
$header = ConvertFrom-Json -AsHashtable $Captures.B[0]
$header.role = @('client')
Assert-PerformanceRefusal 'Capture identity mismatch.' {
    Read-PerformanceCapture @((ConvertTo-Json $header -Compress)) $Manifest $Manifest.clients[1] client
}
$wrongManifest = New-PerformanceManifest
$wrongManifest.scope = @('windows-live')
Assert-PerformanceRefusal 'Invalid Stage 1 performance manifest.' {
    Measure-LivePerformance $wrongManifest -ReadLines { throw 'Unexpected capture read.' }
}

$Captures.B = $Captures.A
Assert-PerformanceReport $Manifest $Captures -Client Fail -ClientReason 'Capture identity mismatch.'
