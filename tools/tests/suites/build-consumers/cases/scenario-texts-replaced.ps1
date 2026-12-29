param($copy, $list)
foreach ($case in $list.Scenarios) { foreach ($field in 'Setup', 'Action', 'Expect', 'MustFail', 'Owner') { $case[$field] = 'x' } }
Assert-Findings (Get-Findings $copy $list) $changedScenarios
