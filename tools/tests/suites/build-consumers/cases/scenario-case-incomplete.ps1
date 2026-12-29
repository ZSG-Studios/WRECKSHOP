param($copy, $list)
$case = $list.Scenarios | Where-Object Id -ceq 'R4-IMPAIRMENT-02'
foreach ($field in 'Setup', 'Action', 'Expect', 'MustFail', 'Owner') {
    $keep = $case[$field]
    $case[$field] = ' '
    Assert-Findings (Get-Findings $copy $list) "consumers: scenario case R4-IMPAIRMENT-02 has no $field", $changedScenarios
    $case[$field] = $keep
}
$case.Stage = 2
Assert-Findings (Get-Findings $copy $list) 'consumers: scenario case R4-IMPAIRMENT-02 has no stage that runs R4', $changedScenarios
