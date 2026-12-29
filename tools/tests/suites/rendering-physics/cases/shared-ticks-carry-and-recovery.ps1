$result=Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
if($result.Owed -ne 60 -or $result.CatchupArrivals -ne 1 -or $result.FinalDebt -ne 0){throw 'Inert original window mismatch'}
'PASS composed original role wire rows, tick identity, carry and recovery'
