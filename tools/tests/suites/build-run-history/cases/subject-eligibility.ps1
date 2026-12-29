$fixtureRuns = @(New-HistoryNames)
foreach ($index in 0..6) {
    $finished = $baseTime.AddMinutes($index).AddSeconds(15).ToString('o')
    New-HistoryFixture $newSubject $fixtureRuns[$index] 'pass' $finished
    New-HistoryFixture $unlistedSubject $fixtureRuns[$index] 'pass' $finished
}
$added = Invoke-RunRetention -DataRoot $data -Subjects $newSubject, $unlistedSubject -CurrentRun $fixtureRuns[6] -WarningAction SilentlyContinue
if ($added.RemovedRuns -ne 2 -or $added.RemovedFolders -ne 6 -or $added.Skipped -ne 1) {
    throw "Unexpected new-subject totals: $($added | ConvertTo-Json -Compress)"
}
Assert-HistoryMirrors $newSubject $fixtureRuns[0..1] $false
Assert-HistoryMirrors $newSubject $fixtureRuns[2..6] $true
Assert-HistoryMirrors $unlistedSubject $fixtureRuns[0..6] $true
