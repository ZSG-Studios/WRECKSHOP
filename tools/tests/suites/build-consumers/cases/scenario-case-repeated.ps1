param($copy, $list)
$list.Scenarios = @($list.Scenarios) + @($list.Scenarios | Where-Object Id -ceq 'R4-IDENTITY-01')
Assert-Findings (Get-Findings $copy $list) 'consumers: scenario case R4-IDENTITY-01 is not listed exactly once', $changedScenarios
