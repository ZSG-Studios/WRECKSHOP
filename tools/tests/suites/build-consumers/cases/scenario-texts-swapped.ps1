param($copy, $list)
$from = $list.Scenarios | Where-Object Id -ceq 'R4-IDENTITY-01'
$to = $list.Scenarios | Where-Object Id -ceq 'R4-REJOIN-01'
foreach ($field in 'Setup', 'Action', 'Expect', 'MustFail') { $to[$field] = $from[$field] }
Assert-Findings (Get-Findings $copy $list) $changedScenarios
