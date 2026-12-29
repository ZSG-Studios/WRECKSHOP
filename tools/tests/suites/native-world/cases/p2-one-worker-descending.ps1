$probe = Get-WorldProbe '0A-P2' 1 'descending'
New-WorldOutcome '0A-P2' (Test-ProbeRun $probe $expectedReport 1 '108 107 106 105 104 103 102 101')
