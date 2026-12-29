param($copy, $list)
($list.Scenarios | Where-Object Id -ceq 'R4-IMPAIRMENT-04').Name = 'rejoin'
Assert-Findings (Get-Findings $copy $list) $changedScenarios
