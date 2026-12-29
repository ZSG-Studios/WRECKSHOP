if((Confirm-H11SoloPause $pause $resume).Owed -ne 0){throw 'Solo pause unexpectedly charged'}
'PASS exact intentional solo pause retains fractional carry'
