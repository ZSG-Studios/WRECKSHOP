$fixtureRuns = @(New-HistoryNames)
# A claim left behind by a dead launch moves the next one on without an error.
$staleTime = $baseTime.AddHours(1)
if (!(Request-RunName '2025-12-27_13-00-00')) { throw 'Could not place the stale claim.' }
$afterStale = New-RunId $staleTime @($testSubject)
if ($afterStale -cne '2025-12-27_13-00-00_02') { throw "Stale claim was reused: $afterStale" }

# Age does not establish release. Preserve old and fresh claims, and unrelated files.
$claims = "$data/tmp/run-claims"
[void](Request-RunName '2025-12-27_13-00-09')
Set-Content -LiteralPath "$claims/notes.txt" -Value 'not a claim'
foreach ($name in '2025-12-27_13-00-00', 'notes.txt') {
    (Get-Item -LiteralPath "$claims/$name").LastWriteTimeUtc = [DateTime]::UtcNow.AddDays(-2)
}
$trimmed = Invoke-RunRetention -DataRoot $data -Subjects $newSubject -CurrentRun $fixtureRuns[6]
if ($trimmed.Skipped -ne 0 -or $trimmed.ClaimsRemoved -ne 0 -or
    !(Test-Path -LiteralPath "$claims/2025-12-27_13-00-00" -PathType Leaf) -or
    !(Test-Path -LiteralPath "$claims/2025-12-27_13-00-09" -PathType Leaf) -or
    !(Test-Path -LiteralPath "$claims/notes.txt" -PathType Leaf)) {
    throw "Unexpected claim trimming: $($trimmed | ConvertTo-Json -Compress)"
}
