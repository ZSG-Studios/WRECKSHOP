$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$updates[1].probeArmed=$false
Refuse 'unarmed update with cached samples' 'solve probes unavailable' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
