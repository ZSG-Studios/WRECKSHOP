$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$visit=$updates[2].fixedPhases[0]
$visit.timelineTick++
Refuse 'AD36 displaced timeline visit' 'fixed phase source identity differs' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
