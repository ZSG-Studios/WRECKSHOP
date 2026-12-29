param($copy, $list)
$row = $list.Heavy | Where-Object Id -ceq 'exports-built'
$row.State = 'passed'
$row.Result = (New-Result $copy 'exports-built' $list) + '.tmp'
Copy-Item -LiteralPath "$copy/$($row.Result -replace '\.tmp$')" -Destination "$copy/$($row.Result)"
Assert-Findings (Get-Findings $copy $list) "consumers: exports-built names no result.json: $($row.Result)"
