$fixtureRuns = @(New-HistoryNames)
# Six newer lists, good and failed, do not push out one real run. Six newer runs do not push out one list.
foreach ($oldIsList in $false, $true) {
    $suiteSubject = if ($oldIsList) { 'workspace/target' } else { 'workspace/consumers' }
    foreach ($index in 0..6) {
        $isList = ($index -gt 0) -ne $oldIsList
        $result = if ($index % 2) { 'fail' } elseif ($isList) { 'listed' } else { 'pass' }
        New-HistoryFixture $suiteSubject $fixtureRuns[$index] $result $baseTime.AddMinutes($index).AddSeconds(15).ToString('o') -ListOnly:$isList
    }
    $apart = Invoke-RunRetention -DataRoot $data -Subjects $suiteSubject -CurrentRun $fixtureRuns[6]
    if ($apart.RemovedRuns -ne 1 -or $apart.Skipped -ne 0) { throw "Unexpected list totals: $($apart | ConvertTo-Json -Compress)" }
    Assert-HistoryMirrors $suiteSubject $fixtureRuns[1] $false
    Assert-HistoryMirrors $suiteSubject ($fixtureRuns[0], $fixtureRuns[2..6] | ForEach-Object { $_ }) $true
}
