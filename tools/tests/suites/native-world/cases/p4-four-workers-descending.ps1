$probe = Get-WorldProbe '0A-P4' 4 'descending'
New-WorldOutcome '0A-P4' (Test-ProbeRun $probe $expectedReport 4 '108 107 106 105 104 103 102 101')
