$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$foreignHeader=$updateHeader.Clone()
$foreignHeader.sessionId=93
Refuse 'borrowed hold from foreign original recorder' 'cross-role producer identities differ' {Confirm-H11RoleWindow $updates $authority $client $foreignHeader $control $solveContexts}
