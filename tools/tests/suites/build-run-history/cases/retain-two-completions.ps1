$fixtureRuns = @(New-HistoryNames)
New-HistoryCompletions @($testSubject, $defaultSubject, $unrelatedSubject) $fixtureRuns
New-HistoryFixture $testSubject $fixtureRuns[7] 'interrupted'
$malformedRun = New-RunId ($baseTime.AddMinutes(-1)) @($testSubject) 'broken-receipt'
New-HistoryFixture $testSubject $malformedRun 'malformed'

$pruned = Invoke-RunRetention -DataRoot $data -Subjects $testSubject -Keep 2 -CurrentRun $fixtureRuns[7] -WarningAction SilentlyContinue
if ($pruned.RemovedRuns -ne 5 -or $pruned.RemovedFolders -ne 15 -or $pruned.Skipped -ne 2) {
    throw "Unexpected Keep 2 totals: $($pruned | ConvertTo-Json -Compress)"
}
Assert-HistoryMirrors $testSubject $fixtureRuns[0..4] $false
Assert-HistoryMirrors $testSubject ($fixtureRuns[5..7] + $malformedRun) $true
Assert-HistoryMirrors $defaultSubject $fixtureRuns[0..6] $true
Assert-HistoryMirrors $unrelatedSubject $fixtureRuns[0..6] $true
