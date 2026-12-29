$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$updates[-1].probeAfter3d.xMetres+=0.01
Refuse 'extra solve after last fixed visit' '3d moved outside the final solve bracket' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
