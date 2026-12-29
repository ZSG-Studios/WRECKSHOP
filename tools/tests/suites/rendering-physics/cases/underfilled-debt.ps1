$client.samples[0].appIntervalNs.value=16666667L
$client.samples[0].confirmedTick=59L;$control.ConfirmedTick=59L;$control.ClientExtraction.ConfirmedTick=59L
$short=$updates[1].Clone()
$short.driver=$short.driver.Clone()
$short.driver.admittedVisits=7
$short.committedAfter=67
$short.fixedStarted=7
$short.fixedFinished=7
$short.timelineAfter=67
$short.fixedPhases=$short.fixedPhases[0..6]
$short.probeAfter2d=$short.fixedPhases[-1].probeAfter2d.sample
$short.probeAfter3d=$short.fixedPhases[-1].probeAfter3d.sample
Refuse 'underfilled shared debt update' 'shared driver admission' {
    Confirm-H11RoleWindow @($updates[0],$short,$updates[2]) $authority $client $updateHeader $control $solveContexts
}
