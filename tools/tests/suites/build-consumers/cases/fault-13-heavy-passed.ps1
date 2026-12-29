param($copy, $list)
foreach ($check in $list.Heavy) {
    $check.State = 'passed'
    $check.Remove('Result')
}
Assert-Findings (Get-Findings $copy $list) @($list.Heavy | ForEach-Object { "consumers: $($_.Id) names no result" })
