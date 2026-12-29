$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$updates[0].h11Hold=$hold.Clone()
Refuse 'duplicate hold across original updates' 'exactly one EN67 hold' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
