$fixtureRuns = @(New-HistoryNames)
New-HistoryFixture $testSubject $fixtureRuns[7] 'interrupted'
$repeat = New-RunId ($baseTime.AddMinutes(7)) @($testSubject) 'history-check'
if ($repeat -cne '2025-12-27_12-07-00_02-history-check') { throw "Unexpected collision name: $repeat" }
