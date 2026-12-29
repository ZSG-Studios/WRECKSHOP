$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if ($result.Hold.WaitNs -ne 1002000000L -or $result.Hold.ResidualNs -ne 4000000L -or
    $result.Hold.NextAdvanceNs -ne 16666667L -or $result.CatchupArrivals -ne 1 -or $result.FinalDebt -ne 0) {
    throw 'Real wait, residual, next advancement or recovery mismatch.'
}
'PASS distinct Sink wait and driver durations preserve residual and new arrival'
