$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$visit=$updates[2].fixedPhases[0]
$kept=$authority.samples
$authority.samples=@($kept)+@($kept | Where-Object tick -eq 69)
Refuse 'AD36 duplicate interior tick' 'Duplicate original tick identity' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
