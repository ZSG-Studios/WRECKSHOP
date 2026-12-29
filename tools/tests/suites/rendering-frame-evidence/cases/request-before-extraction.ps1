$logs = New-ReadbackLog
$result = Get-LiveVisualEvidence @logs
if ($result.extraction -ne 2 -or $result.movementExtraction -ne 2 -or $result.frames.Count -ne 1 -or
    $result.frames[0].logLine -ne 4 -or $result.frames[0].extractionLine -ne 3 -or
    $result.frames[0].name -cne 'contact.png' -or $result.frames[0].frame -cne '125' -or
    $result.frames[0].sha256 -cne '039058C6F2C0CB492C533B0A4D14EF77CC0F78ABCCCED5287D84A1A2011CFB81') {
    throw 'The joined request, extraction, readback or digest differs'
}
'PASS frame request precedes extraction'
