param($copy, $list)
foreach ($case in $list.Scenarios) { $case.Stage = 1 }
Assert-Findings (Get-Findings $copy $list) $changedScenarios
