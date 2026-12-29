$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$visit=$updates[2].fixedPhases[0]
$control.ClientExtraction.Epoch=2
Refuse 'AD36 mismatched extraction epoch' 'render-extraction association' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
