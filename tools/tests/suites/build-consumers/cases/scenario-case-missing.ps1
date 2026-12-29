param($copy, $list)
$list.Scenarios = @($list.Scenarios | Where-Object Id -cne 'R4-REJOIN-02')
Assert-Findings (Get-Findings $copy $list) 'consumers: scenario case R4-REJOIN-02 is not listed exactly once', $changedScenarios
