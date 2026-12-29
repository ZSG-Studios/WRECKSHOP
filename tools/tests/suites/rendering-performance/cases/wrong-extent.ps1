param([hashtable]$Manifest, [hashtable]$Captures, [hashtable]$Cache)

foreach ($field in 'qualityProfile', 'displayMillihz') {
    $row = ConvertFrom-Json -AsHashtable $Captures.B[101]
    $row[$field].value = @($row[$field].value)
    Assert-PerformanceRefusal "Invalid $field metric." {
        Test-ClientPerformance @{ rows = @($row) } $Manifest $Manifest.clients[1] @{}
    }
}
Set-PerformanceSample $Captures.B 101 @{ renderExtent = @{ value = @(640, 360) } }
Assert-PerformanceReport $Manifest $Captures -Client Fail -ClientReason 'Client renderExtent differs from the frozen profile.'
