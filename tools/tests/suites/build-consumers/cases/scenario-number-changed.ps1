param($copy, $list)
$list.Network.Impaired.LossPercent = 0
Assert-Findings (Get-Findings $copy $list) $changedScenarios
