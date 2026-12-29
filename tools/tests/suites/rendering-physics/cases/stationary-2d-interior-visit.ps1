$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$visit=$updates[2].fixedPhases[0]
$space='2d'
$before=$visit["probeBefore$space"].sample
$after=$visit["probeAfter$space"].sample
$after.xMetres=$before.xMetres
Refuse "AD36 stationary $space at interior visit" 'not one fixed integration' { Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts }
