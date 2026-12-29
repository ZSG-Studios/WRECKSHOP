$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if($result.Owed -ne 60){throw 'Delayed confirmation changed Host verdict'}
'PASS delayed original confirmation with exact extraction association'
