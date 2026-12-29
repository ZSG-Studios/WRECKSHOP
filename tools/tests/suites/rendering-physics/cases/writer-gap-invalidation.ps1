$result=Confirm-H11PressureGap $loss 2 3
if($result.Window -cne 'Unavailable' -or $result.DroppedRecords -ne 2){throw 'Missing invalidation'}
'PASS exact writer gap invalidates affected sequence window'
