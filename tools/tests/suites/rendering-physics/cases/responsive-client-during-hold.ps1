$client.samples[0].appIntervalNs.value=16666667L
$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if($result.Owed -ne 60){throw 'Responsive original frame changed Host verdict'}
'PASS responsive client frame during original Host stall'
