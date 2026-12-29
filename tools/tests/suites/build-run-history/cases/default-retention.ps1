$fixtureRuns = @(New-HistoryNames)
New-HistoryCompletions @($defaultSubject, $unrelatedSubject) $fixtureRuns
$default = Invoke-RunRetention -DataRoot $data -Subjects $defaultSubject -CurrentRun $fixtureRuns[6]
if ($default.RemovedRuns -ne 2 -or $default.RemovedFolders -ne 6 -or $default.Skipped -ne 0) {
    throw "Unexpected default retention totals: $($default | ConvertTo-Json -Compress)"
}
Assert-HistoryMirrors $defaultSubject $fixtureRuns[0..1] $false
Assert-HistoryMirrors $defaultSubject $fixtureRuns[2..6] $true
Assert-HistoryMirrors $unrelatedSubject $fixtureRuns[0..6] $true
