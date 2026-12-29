param($copy, $list)
$row = $list.Heavy | Where-Object Id -ceq 'exports-built'
$row.State = 'passed'
$row.Result = New-Result $copy 'exports-built' $list
Edit-File "$copy/$($row.Result)" '"result": "pass"' '"result": "fail"'
Assert-Findings (Get-Findings $copy $list) "consumers: exports-built names a result that did not pass: $($row.Result)"
Set-Content -LiteralPath "$copy/$($row.Result)" -Value '{ "subject": "work'
Assert-Findings (Get-Findings $copy $list) "consumers: exports-built names an unreadable result: $($row.Result)"
Test-ConsumerResultResolution $copy
Test-ConsumerGuestResolution $copy
