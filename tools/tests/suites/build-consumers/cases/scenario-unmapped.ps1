param($copy, $list)
$list.Scenarios = @($list.Scenarios | Where-Object Name -cne 'rejoin')
Assert-Findings (Get-Findings $copy $list) @(@('consumers: scenario rejoin is not mapped', $changedScenarios) +
    @(1..7 | ForEach-Object { "consumers: scenario case R4-REJOIN-0$_ is not listed exactly once" }))
