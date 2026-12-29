$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$updates[2].sendEndOffsetNs=999L
Refuse 'send before fixed completion' 'H11 update phase order reversed' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
